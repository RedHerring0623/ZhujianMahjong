"""Friendships, private invitations, public profiles and completed match summaries."""
import json
import secrets
import time

from lobby import ONLINE_WINDOW, Rejected, field, members

ROUTES = {"friend", "decline", "challenge", "dismiss", "unfriend", "block", "unblock", "preferences"}
PROFILE_ROUTES = {"profile", "history", "ranking"}


def migrate(db):
    for table, fields in {
        "challenges": {"expires": "INTEGER DEFAULT 0", "invitation": "TEXT DEFAULT ''"},
        "users": {"quiet": "INTEGER DEFAULT 0", "muted_until": "INTEGER DEFAULT 0"},
    }.items():
        present = {r["name"] for r in db.execute(f"PRAGMA table_info({table})")}
        for name, spec in fields.items():
            if name not in present:
                db.execute(f"ALTER TABLE {table} ADD COLUMN {name} {spec}")
    db.executescript("""
        CREATE TABLE IF NOT EXISTS blocks(
            uid INTEGER REFERENCES users, other INTEGER REFERENCES users, PRIMARY KEY(uid,other));
        CREATE TABLE IF NOT EXISTS last_invite(
            sender INTEGER REFERENCES users, target INTEGER REFERENCES users, sent INTEGER,
            PRIMARY KEY(sender,target));
        CREATE INDEX IF NOT EXISTS incoming ON challenges(target,expires);
        CREATE INDEX IF NOT EXISTS pending_friends ON friends(target,accepted);
        CREATE TABLE IF NOT EXISTS results(
            id INTEGER PRIMARY KEY, code TEXT, rev INTEGER, title TEXT, ended INTEGER,
            early INTEGER, modded INTEGER, players TEXT, hands TEXT, UNIQUE(code,rev));
        CREATE TABLE IF NOT EXISTS results_by_player(
            result INTEGER REFERENCES results, uid INTEGER REFERENCES users, seat INTEGER,
            delta INTEGER, PRIMARY KEY(result,uid));
        CREATE INDEX IF NOT EXISTS player_matches ON results_by_player(uid,result);
    """)


def person(db, name):
    row = db.execute("SELECT id,name,avatar,points,quiet FROM users WHERE name=?", (name,)).fetchone()
    if row is None:
        raise Rejected("未找到该玩家")
    return row


def blocked(db, uid, other):
    return db.execute("""SELECT 1 FROM blocks WHERE (uid=? AND other=?) OR (uid=? AND other=?)""",
                      (uid, other, other, uid)).fetchone() is not None


def friendship(db, uid, other):
    return db.execute("""SELECT sender,accepted FROM friends WHERE
        (sender=? AND target=?) OR (sender=? AND target=?)""", (uid, other, other, uid)).fetchone()


def roster(db, uid):
    now = int(time.time())
    return [dict(r) for r in db.execute("""SELECT u.name,u.points,u.avatar,f.accepted,f.sender=? AS outgoing,
        CASE WHEN NOT EXISTS(SELECT 1 FROM sessions t WHERE t.uid=u.id AND t.seen>=? AND t.expires>?)
            THEN 'offline' ELSE COALESCE(r.status,'idle') END AS presence,
        CASE WHEN f.accepted AND NOT r.private AND r.status='waiting' THEN r.code END AS room_code
        FROM friends f JOIN users u ON u.id=CASE WHEN f.sender=? THEN f.target ELSE f.sender END
        LEFT JOIN seats s ON s.uid=u.id AND s.active=1 LEFT JOIN rooms r ON r.code=s.code
        WHERE f.sender=? OR f.target=?
        ORDER BY f.accepted ASC, presence='offline',presence!='idle',u.name""",
        (uid, now-ONLINE_WINDOW, now, uid, uid, uid))]


def invitations(db, uid):
    return [dict(r) for r in db.execute("""SELECT u.name,u.avatar,c.code,r.title,r.characters,r.allow_watch,r.auto_play,
        r.pin_hash IS NOT NULL AS locked,r.modset!='' AS modded,c.expires,c.invitation,
        (SELECT count(*) FROM seats s WHERE s.code=r.code) AS taken
        FROM challenges c JOIN rooms r USING(code) JOIN users u ON u.id=c.sender
        WHERE c.target=? AND r.status='waiting' AND c.expires>? ORDER BY c.expires DESC""",
        (uid, int(time.time())))]


def check_invitation(db, uid, body):
    invitation = field(body, "invitation", 64)
    code = field(body, "code", 6)
    if not db.execute("""SELECT 1 FROM challenges WHERE target=? AND code=?
                         AND invitation=? AND expires>?""", (uid, code, invitation, int(time.time()))).fetchone():
        raise Rejected("邀请已失效", 410)
    return code


def update(db, uid, route, body):
    if route == "preferences":
        if "quiet" in body:
            if type(body["quiet"]) is not bool:
                raise Rejected("请检查免打扰设置")
            db.execute("UPDATE users SET quiet=? WHERE id=?", (body["quiet"], uid))
            if body["quiet"]:
                db.execute("DELETE FROM challenges WHERE target=?", (uid,))
        if "avatar" in body:
            if type(body["avatar"]) is not int or not 0 <= body["avatar"] < 12:
                raise Rejected("请选择有效头像")
            db.execute("UPDATE users SET avatar=? WHERE id=?", (body["avatar"], uid))
        return
    if route == "dismiss":
        code = check_invitation(db, uid, body)
        db.execute("DELETE FROM challenges WHERE target=? AND code=?", (uid, code))
        return

    other = person(db, field(body, "name", 20))
    target = other["id"]
    if target == uid:
        raise Rejected("请选择其他已注册用户")
    pair = (uid, target, target, uid)
    if route in ("unfriend", "block"):
        db.execute("DELETE FROM friends WHERE (sender=? AND target=?) OR (sender=? AND target=?)", pair)
        db.execute("DELETE FROM challenges WHERE (sender=? AND target=?) OR (sender=? AND target=?)", pair)
        if route == "block":
            db.execute("INSERT OR IGNORE INTO blocks VALUES(?,?)", (uid, target))
        return
    if route == "unblock":
        db.execute("DELETE FROM blocks WHERE uid=? AND other=?", (uid, target))
        return
    if blocked(db, uid, target):
        raise Rejected("目前无法联系这位玩家", 403)
    link = friendship(db, uid, target)
    if route == "friend":
        if not link:
            db.execute("INSERT INTO friends(sender,target) VALUES(?,?)", (uid, target))
        elif link["sender"] == target and not link["accepted"]:
            db.execute("UPDATE friends SET accepted=1 WHERE sender=? AND target=?", (target, uid))
        else:
            raise Rejected("已添加或正在等待对方接受")
    elif route == "decline":
        db.execute("DELETE FROM friends WHERE sender=? AND target=? AND accepted=0", (target, uid))
    elif route == "challenge":
        code = field(body, "code", 6)
        room = db.execute("""SELECT 1 FROM seats JOIN rooms USING(code)
            WHERE uid=? AND active AND code=? AND status='waiting'""", (uid, code)).fetchone()
        if not link or not link["accepted"] or not room:
            raise Rejected("请在等候中的房间邀请好友")
        if other["quiet"]:
            raise Rejected("好友已开启免打扰")
        if db.execute("SELECT 1 FROM seats WHERE uid=? AND active", (target,)).fetchone():
            raise Rejected("好友已在其他牌桌")
        if len(members(db, code)) == 4:
            raise Rejected("房间已满")
        now = int(time.time())
        if db.execute("SELECT 1 FROM removals WHERE uid=? AND code=? AND until_ts>?",
                      (target, code, now)).fetchone():
            raise Rejected("该玩家刚被移出房间，请稍后再试")
        if db.execute("SELECT 1 FROM last_invite WHERE sender=? AND target=? AND sent>?",
                      (uid, target, now-15)).fetchone():
            raise Rejected("请在 15 秒后再次邀请", 429)
        db.execute("DELETE FROM challenges WHERE expires<=?", (now,))
        db.execute("INSERT OR REPLACE INTO last_invite VALUES(?,?,?)", (uid, target, now))
        db.execute("""INSERT OR REPLACE INTO challenges(code,sender,target,expires,invitation)
                      VALUES(?,?,?,?,?)""", (code, uid, target, now+60, secrets.token_hex(12)))


def save_result(db, room, players, history, early):
    if not history:
        return
    # Only names, winners and deltas are needed. Never store hands or deck previews here.
    hands = [{"winner": h["winner"], "delta": h["delta"]} for h in history]
    names = [p["name"] for p in players]
    result = db.execute("""INSERT INTO results(code,rev,title,ended,early,modded,players,hands)
        VALUES(?,?,?,?,?,?,?,?)""", (room["code"], room["rev"], room["title"], int(time.time()),
        early, bool(room["modset"]), json.dumps(names, ensure_ascii=False), json.dumps(hands))).lastrowid
    db.executemany("INSERT INTO results_by_player VALUES(?,?,?,?)", [
        (result, p["uid"], p["seat"], sum(h["delta"][p["seat"]] for h in hands))
        for p in players if not p["is_bot"]])


def read(db, uid, route, body):
    if route == "ranking":
        top = db.execute("SELECT name,avatar,points FROM users ORDER BY points DESC,name LIMIT 50")
        return {"ranking": [dict(row) for row in top]}
    if route == "profile":
        user = person(db, field(body, "name", 20))
        stats = db.execute("""SELECT count(*),coalesce(sum(p.delta>0),0)
            FROM results_by_player p JOIN results r ON r.id=p.result
            WHERE p.uid=? AND r.modded=0""", (user["id"],)).fetchone()
        return {"name": user["name"], "points": user["points"], "avatar": user["avatar"],
                "games": stats[0], "positive": stats[1]}
    games = []
    for row in db.execute("""SELECT r.title,r.ended,r.early,r.modded,r.players,r.hands,p.seat,p.delta
            FROM results_by_player p JOIN results r ON r.id=p.result
            WHERE p.uid=? ORDER BY p.result DESC LIMIT 30""", (uid,)):
        entry = dict(row)
        for key in ("players", "hands"):
            entry[key] = json.loads(entry[key])
        games.append(entry)
    recent = db.execute("""SELECT u.name,u.points,u.avatar FROM results_by_player p
        JOIN results_by_player q ON q.result=p.result JOIN users u ON u.id=q.uid
        WHERE p.uid=? AND q.uid!=? GROUP BY q.uid ORDER BY max(p.result) DESC LIMIT 20""", (uid, uid))
    return {"games": games, "recent": [dict(r) for r in recent]}
