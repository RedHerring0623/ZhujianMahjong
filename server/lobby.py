"""Room directory and waiting-room rules. Calls run inside the service transaction."""
from collections import OrderedDict
import hashlib
import hmac
import re
import secrets
import time
import unicodedata

ONLINE_WINDOW = 35
TAKEOVER_AFTER = 90
ROOM_ROUTES = {"create", "join", "quick", "leave", "rematch", "ready", "settings",
               "kick", "remove_bot", "transfer", "add_bot", "disband"}


class Rejected(Exception):
    def __init__(self, message, status=400):
        super().__init__(message)
        self.status = status


def migrate(db):
    # No rewrite of previous seats or checkpoints. Old rooms stay code-only.
    columns = {
        "rooms": {"modset": "TEXT NOT NULL DEFAULT ''", "title": "TEXT NOT NULL DEFAULT ''",
                  "private": "INTEGER DEFAULT 1", "managed": "INTEGER DEFAULT 0",
                  "host_uid": "INTEGER REFERENCES users", "pin_salt": "BLOB", "pin_hash": "BLOB",
                  "characters": "INTEGER DEFAULT 0", "bot_level": "INTEGER DEFAULT 0",
                  "hand": "INTEGER DEFAULT 0", "allow_watch": "INTEGER DEFAULT 0",
                  "audience": "TEXT", "auto_play": "INTEGER NOT NULL DEFAULT 0"},
        "seats": {"ready": "INTEGER DEFAULT 0", "again": "INTEGER DEFAULT 0", "ready_rev": "INTEGER DEFAULT 0",
                  "active_at": "INTEGER NOT NULL DEFAULT 0"},
        "sessions": {"seen": "INTEGER DEFAULT 0"},
        "users": {"avatar": "INTEGER NOT NULL DEFAULT 0"},
    }
    for table, fields in columns.items():
        present = {row["name"] for row in db.execute(f"PRAGMA table_info({table})")}
        for key, spec in fields.items():
            if key not in present:
                db.execute(f"ALTER TABLE {table} ADD COLUMN {key} {spec}")
    db.execute("CREATE INDEX IF NOT EXISTS presence ON sessions(uid,seen)")
    db.execute("CREATE INDEX IF NOT EXISTS open_rooms ON rooms(private,status)")
    db.execute("""CREATE TABLE IF NOT EXISTS removals(
        code TEXT REFERENCES rooms, uid INTEGER REFERENCES users, until_ts INTEGER,
        PRIMARY KEY(code,uid))""")


def field(body, key, limit, strip=True):
    value = body.get(key)
    if not isinstance(value, str) or not value or len(value) > limit:
        raise Rejected("请检查输入内容")
    return value.strip() if strip else value


def plain_text(value, limit):
    if (not isinstance(value, str) or not value.strip() or len(value) > limit or
            any(unicodedata.category(c) in ("Cc", "Cs", "Cf", "Zl", "Zp") for c in value)):
        raise Rejected(f"请输入 1 至 {limit} 个字，不含换行或控制符")
    return value.strip()


def password_hash(password, salt):
    return hashlib.pbkdf2_hmac("sha256", password.encode(), salt, 350000)


def active(db, uid):
    return db.execute("""SELECT rooms.*, seats.seat, seats.ready_rev FROM seats JOIN rooms USING(code)
        WHERE uid=? AND active=1""", (uid,)).fetchone()


def summary(db, uid):
    # Frequent polls never need the referee checkpoint.
    return db.execute("""SELECT code,title,seat,status,rev,private,managed,characters,bot_level,allow_watch,auto_play,
        pin_hash IS NOT NULL AS locked,views IS NOT NULL AS has_game,modset
        FROM seats JOIN rooms USING(code) WHERE uid=? AND active=1""", (uid,)).fetchone()


def members(db, code):
    now = int(time.time())
    return [dict(row) for row in db.execute("""SELECT seat, COALESCE(name, '人机 ' || (seat+1)) AS name,
        COALESCE(points,0) AS points, uid, uid IS NULL AS is_bot, COALESCE(avatar,0) AS avatar,
        ready,again,active, uid IS NULL OR EXISTS(
            SELECT 1 FROM sessions t WHERE t.uid=seats.uid AND t.seen>=? AND t.expires>?) AS online,
        uid IS NOT NULL AND active AND r.status='playing' AND r.auto_play AND active_at>0
            AND active_at<=? AND NOT EXISTS(
                SELECT 1 FROM sessions t WHERE t.uid=seats.uid AND t.seen>? AND t.expires>?) AS delegated
        FROM seats JOIN rooms r USING(code) LEFT JOIN users ON users.id=seats.uid WHERE code=? ORDER BY seat""",
        (now-ONLINE_WINDOW, now, now-TAKEOVER_AFTER, now-TAKEOVER_AFTER, now, code))]


def room_host(db, code):
    return db.execute("""SELECT seat,uid,name FROM seats s JOIN rooms r USING(code)
        JOIN users u ON u.id=s.uid WHERE s.code=?
        ORDER BY s.active DESC, (s.uid=r.host_uid) DESC, s.rowid LIMIT 1""", (code,)).fetchone()


def room_info(db, room):
    host = room_host(db, room["code"])
    players = members(db, room["code"])
    for p in players:
        p["ready"] = bool(not room["managed"] or p["ready"] or p["is_bot"] or p["uid"] == host["uid"])
    return {"code": room["code"], "title": room["title"] or host["name"]+"的牌局",
            "host_seat": host["seat"], "host": host["name"], "members": players,
            "seat": room["seat"], "status": room["status"], "rev": room["rev"],
            "locked": bool(room["locked"]), "private": bool(room["private"]),
            "managed": bool(room["managed"]), "characters": bool(room["characters"]),
            "bot_level": room["bot_level"], "allow_watch": bool(room["allow_watch"]),
            "auto_play": bool(room["auto_play"]), "can_end_match":
                room["status"] == "playing" and room["seat"] == host["seat"]}


def directory(db, uid, modset):
    # Only public metadata is queried. Neither views nor password material nor
    # the private expansion signature are sent with the directory.
    now = int(time.time())
    rows = db.execute("""WITH friends_of AS (
            SELECT CASE sender WHEN ? THEN target ELSE sender END AS id
            FROM friends WHERE accepted AND (sender=? OR target=?)
        ), listed AS (
            SELECT r.code, r.title, r.status, r.characters, r.bot_level, r.hand, r.allow_watch, r.auto_play,
            r.pin_hash IS NOT NULL AS locked, r.modset!='' AS modded,
            (r.modset='' OR r.modset=?) AS compatible, count(s.seat) AS taken,
            sum(s.uid IS NULL) AS bots, max(s.uid IN (SELECT id FROM friends_of)) AS friend,
            (SELECT h.uid FROM seats h WHERE h.code=r.code AND h.uid IS NOT NULL AND h.active
                ORDER BY h.rowid LIMIT 1) AS first_uid, r.host_uid,
            EXISTS(SELECT 1 FROM removals x WHERE x.code=r.code AND x.uid=? AND x.until_ts>?) AS removed
            FROM rooms r JOIN seats s ON s.code=r.code AND s.active
            WHERE r.private=0 AND r.status IN ('waiting','playing') GROUP BY r.code
        )
        SELECT l.code,l.title,l.status,l.characters,l.bot_level,l.hand,l.locked,l.modded,l.allow_watch,l.auto_play,
               l.compatible,l.taken,l.bots,l.friend,l.removed,u.name AS host,u.avatar,
               EXISTS(SELECT 1 FROM sessions t WHERE t.uid=u.id AND t.seen>=? AND t.expires>?) AS online
        FROM listed l JOIN users u ON u.id=coalesce(l.host_uid,l.first_uid)
        ORDER BY (l.status='waiting' AND l.taken<4 AND l.compatible AND NOT l.removed) DESC,
                 online DESC,l.taken DESC,l.code""",
        (uid, uid, uid, modset if isinstance(modset, str) else "", uid, now, now-ONLINE_WINDOW, now))
    return [dict(row) for row in rows]


def require_modset(required, body):
    if required and required != body.get("modset"):
        raise Rejected("扩展包与房间不一致，请安装相同版本并重启游戏", 412)


def rules(body, default_characters=False, default_level=0):
    characters = body.get("characters", default_characters)
    level = body.get("bot_level", default_level)
    if type(characters) is not bool or type(level) is not int or level not in (0, 1):
        raise Rejected("角色模式或人机难度设置无效")
    return characters, level


def configure(db, uid, code, body):
    old = db.execute("SELECT * FROM rooms WHERE code=?", (code,)).fetchone()
    username = db.execute("SELECT name FROM users WHERE id=?", (uid,)).fetchone()[0]
    title = body.get("title", old["title"])
    title = plain_text(username[:13]+"的牌局" if title == "" else title, 16)
    private = body.get("private", bool(old["private"]))
    if type(private) is not bool:
        raise Rejected("请选择公开或私人房间")
    salt, digest = old["pin_salt"], old["pin_hash"]
    if "room_password" in body:
        pin = body["room_password"]
        if not isinstance(pin, str) or (pin and not re.fullmatch("[a-zA-Z0-9]{4,12}", pin)):
            raise Rejected("房间密码为 4 至 12 位字母或数字")
        salt = secrets.token_bytes(16) if pin else None
        digest = password_hash(pin, salt) if pin else None
    chars, level = rules(body, bool(old["characters"]), old["bot_level"])
    watch = body.get("allow_watch", bool(old["allow_watch"]) and not private and digest is None)
    if type(watch) is not bool or (watch and (private or digest is not None)):
        raise Rejected("只有公开且无密码的房间可以开启观战")
    auto_play = body.get("auto_play", bool(old["auto_play"]))
    if type(auto_play) is not bool:
        raise Rejected("断线托管设置无效")
    if (chars, level, watch, auto_play) != (old["characters"], old["bot_level"], old["allow_watch"], old["auto_play"]):
        db.execute("UPDATE seats SET ready=0,ready_rev=? WHERE code=?", (old["rev"]+1, code))
    db.execute("""UPDATE rooms SET title=?,private=?,pin_salt=?,pin_hash=?,characters=?,bot_level=?,
                  allow_watch=?,auto_play=? WHERE code=?""", (title, private, salt, digest, chars, level, watch, auto_play, code))


# A failed request rolls back its database transaction. Keep the short-lived
# limiter outside that transaction, bounded and serialized by BEGIN IMMEDIATE.
_attempts = OrderedDict()


def check_password(room, uid, body):
    if room["pin_hash"] is None:
        return
    if not body.get("room_password"):
        raise Rejected("请输入房间密码", 428)
    key = (room["code"], uid, room["pin_salt"])
    now = time.monotonic()
    attempts = [t for t in _attempts.get(key, ()) if now-t < 60]
    if len(attempts) >= 5:
        raise Rejected("密码错误次数过多，请稍后重试", 429)
    pin = field(body, "room_password", 12, strip=False)
    if not hmac.compare_digest(password_hash(pin, room["pin_salt"]), room["pin_hash"]):
        _attempts[key] = attempts + [now]
        _attempts.move_to_end(key)
        if len(_attempts) > 4096:
            _attempts.popitem(last=False)
        raise Rejected("房间密码错误", 403)
    _attempts.pop(key, None)


def enter(db, uid, route, body, modset):
    if route == "create":
        while True:
            code = str(secrets.randbelow(900000)+100000)
            if not db.execute("SELECT 1 FROM rooms WHERE code=?", (code,)).fetchone():
                break
        # Legacy clients cannot ready up or specify visibility. Keep their rooms off the list.
        managed = body.get("lobby_api") == 1 or any(k in body for k in (
            "title", "room_password", "private", "characters", "bot_level", "allow_watch", "auto_play"))
        db.execute("""INSERT INTO rooms(code,status,modset,managed,private,host_uid)
                      VALUES(?,'waiting',?,?,?,?)""", (code, modset, managed, not managed, uid))
        configure(db, uid, code, body)
    else:
        if route == "quick":
            choice = next((r for r in directory(db, uid, body.get("modset", ""))
                           if r["status"] == "waiting" and r["taken"] < 4 and r["compatible"]
                           and r["online"] and not r["locked"] and not r["removed"]
                           and r["modded"] == body.get("modded", False)), None)
            if not choice:
                raise Rejected("暂无可快速加入的房间，可以创建一桌", 404)
            code = choice["code"]
        else:
            code = field(body, "code", 6)
        target = db.execute("SELECT * FROM rooms WHERE code=? AND status='waiting'", (code,)).fetchone()
        if not target:
            raise Rejected("房间不存在或已经开始")
        require_modset(target["modset"], body)
        if db.execute("SELECT 1 FROM removals WHERE uid=? AND code=? AND until_ts>?",
                      (uid, code, int(time.time()))).fetchone():
            raise Rejected("刚被移出房间，请稍后再试", 403)
        check_password(target, uid, body)
        if target["managed"] and body.get("lobby_api") != 1:
            raise Rejected("此房需要新版客户端，请更新后再加入", 412)
    free = set(range(4)) - {p["seat"] for p in members(db, code)}
    if not free:
        raise Rejected("房间已满")
    db.execute("INSERT INTO seats(code,seat,uid) VALUES(?,?,?)", (code, min(free), uid))
    db.execute("UPDATE rooms SET rev=rev+1 WHERE code=?", (code,))
    db.execute("""UPDATE seats SET ready_rev=(SELECT rev FROM rooms WHERE code=?)
                  WHERE uid=? AND code=?""", (code, uid, code))
    db.execute("DELETE FROM challenges WHERE target=?", (uid,))
    if len(free) == 1:
        db.execute("DELETE FROM challenges WHERE code=?", (code,))


def close(db, code):
    updated = db.execute("""UPDATE rooms SET status='closed',rev=rev+1,audience=NULL, pin_hash=NULL, pin_salt=NULL
                            WHERE code=? AND status IN ('waiting','playing')""", (code,))
    if updated.rowcount:
        db.execute("UPDATE seats SET active=0 WHERE code=?", (code,))
        db.execute("DELETE FROM challenges WHERE code=?", (code,))


def reset(db, code):
    db.execute("""UPDATE rooms SET status='waiting',state=NULL,views=NULL,audience=NULL,hand=0,rev=rev+1 WHERE code=?""",
               (code,))
    db.execute("""UPDATE seats SET ready=0,again=0,active_at=0,ready_rev=(SELECT rev FROM rooms WHERE code=?)
                  WHERE code=?""", (code, code))


def finish_choice(db, uid, route, code):
    # Preserve the final scoreboard until every remaining human has opted in.
    if route == "leave":
        db.execute("UPDATE seats SET active=0 WHERE code=? AND uid=?", (code, uid))
    else:
        db.execute("UPDATE seats SET again=1 WHERE code=? AND uid=?", (code, uid))
    remaining = db.execute("SELECT again FROM seats WHERE code=? AND active AND uid IS NOT NULL",
                           (code,)).fetchall()
    if remaining and all(r["again"] for r in remaining):
        db.execute("DELETE FROM seats WHERE code=? AND active=0", (code,))
        host = room_host(db, code)
        db.execute("UPDATE rooms SET host_uid=? WHERE code=?", (host["uid"], code))
        reset(db, code)


def manage(db, uid, room, route, body):
    code = room["code"]
    if room["status"] == "finished" and route in ("leave", "rematch"):
        if route == "rematch" and (type(body.get("rev")) is not int or body["rev"] != room["rev"]):
            raise Rejected("结算已更新", 409)
        finish_choice(db, uid, route, code)
        return
    if room["status"] != "waiting":
        raise Rejected("对局进行中，重新登录可回到本桌")
    host = room_host(db, code)
    if route == "leave":
        if "rev" in body and body["rev"] != room["rev"]:
            raise Rejected("房间已更新，请重试", 409)
        db.execute("DELETE FROM seats WHERE code=? AND uid=?", (code, uid))
        db.execute("DELETE FROM challenges WHERE code=? AND sender=?", (code, uid))
        successor = room_host(db, code)
        if not successor:
            close(db, code)
            return
        db.execute("UPDATE rooms SET host_uid=?,rev=rev+1 WHERE code=?", (successor["uid"], code))
        return
    # Concurrent ready clicks are independent. A setting change or the player's
    # own newer click makes an older decision invalid.
    minimum = room["ready_rev"] if route=="ready" else room["rev"]
    if type(body.get("rev")) is not int or not minimum <= body["rev"] <= room["rev"]:
        raise Rejected("房间已更新，请重试", 409)
    if uid != host["uid"] and route != "ready":
        raise Rejected("仅房主可以管理房间", 403)
    if route == "disband":
        close(db, code)
        return
    require_modset(room["modset"], body)
    players = members(db, code)
    if route == "ready":
        if not room["managed"] or uid == host["uid"] or type(body.get("ready")) is not bool:
            raise Rejected("准备操作无效")
        db.execute("UPDATE seats SET ready=?,ready_rev=? WHERE code=? AND uid=?",
                   (body["ready"], room["rev"]+1, code, uid))
    elif route == "settings" and room["managed"]:
        configure(db, uid, code, body)
    elif route == "add_bot":
        free = set(range(4)) - {p["seat"] for p in players}
        if not free:
            raise Rejected("房间已满")
        db.execute("INSERT INTO seats(code,seat,uid) VALUES(?,?,NULL)", (code, min(free)))
        if len(free) == 1:
            db.execute("DELETE FROM challenges WHERE code=?", (code,))
    elif route in ("transfer", "kick", "remove_bot"):
        seat = body.get("seat")
        target = next((p for p in players if p["seat"] == seat), None)
        if type(seat) is not int or not target or seat == host["seat"] or (
                (route == "remove_bot") != bool(target["is_bot"])):
            raise Rejected("请选择有效座位")
        if route == "transfer":
            db.execute("UPDATE rooms SET host_uid=? WHERE code=?", (target["uid"], code))
            db.execute("UPDATE seats SET ready=0,ready_rev=? WHERE code=? AND uid=?", (room["rev"]+1, code, uid))
        else:
            db.execute("DELETE FROM seats WHERE code=? AND seat=?", (code, seat))
            if route == "kick":
                db.execute("DELETE FROM challenges WHERE code=? AND sender=?", (code, target["uid"]))
                db.execute("INSERT OR REPLACE INTO removals VALUES(?,?,?)",
                           (code, target["uid"], int(time.time())+60))
    else:
        raise Rejected("操作不适用于当前房间")
    db.execute("UPDATE rooms SET rev=rev+1 WHERE code=?", (code,))


def start_options(room, players, host, body):
    if not room["managed"]:
        return rules(body)
    expected = (bool(room["characters"]), room["bot_level"])
    if rules(body, *expected) != expected:
        raise Rejected("请在房间设置中修改玩法", 409)
    if any(not p["is_bot"] and p["uid"] != host["uid"] and not p["ready"] for p in players):
        raise Rejected("请等待其他玩家准备")
    if any(not p["online"] for p in players if not p["is_bot"] and p["uid"]!=host["uid"]):
        raise Rejected("还有玩家离线，请等待重连或调整座位")
    return expected
