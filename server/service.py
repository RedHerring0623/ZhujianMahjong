import hashlib
import hmac
import json
import os
from pathlib import Path
import re
import secrets
import sqlite3
import time
from contextlib import contextmanager

from engine import Engine
import lobby
import community
import chat
from lobby import Rejected, active, field, members, password_hash, require_modset, room_host

DATA = Path(os.getenv("MAHJONG_DATA", Path(__file__).resolve().parent / "data"))
engine = Engine()


@contextmanager
def database(write=False):
    db = sqlite3.connect(DATA / "mahjong.sqlite3", timeout=65)
    db.row_factory = sqlite3.Row
    db.execute("PRAGMA foreign_keys=ON")
    try:
        db.execute("BEGIN IMMEDIATE" if write else "BEGIN")
        yield db
        db.commit()
    finally:
        db.close()


def initialize():
    DATA.mkdir(parents=True, exist_ok=True)
    with database(True) as db:
        db.executescript("""
        PRAGMA journal_mode=WAL;
        CREATE TABLE IF NOT EXISTS users(
            id INTEGER PRIMARY KEY, name TEXT NOT NULL UNIQUE COLLATE NOCASE,
            salt BLOB NOT NULL, password BLOB NOT NULL, points INTEGER NOT NULL DEFAULT 0);
        CREATE TABLE IF NOT EXISTS invites(code TEXT PRIMARY KEY, used_by INTEGER REFERENCES users);
        CREATE TABLE IF NOT EXISTS sessions(token TEXT PRIMARY KEY, uid INTEGER REFERENCES users, expires INTEGER);
        CREATE TABLE IF NOT EXISTS friends(sender INTEGER REFERENCES users, target INTEGER REFERENCES users,
            accepted INTEGER DEFAULT 0, PRIMARY KEY(sender,target));
        CREATE TABLE IF NOT EXISTS rooms(code TEXT PRIMARY KEY, status TEXT NOT NULL, rev INTEGER DEFAULT 0,
            state TEXT, views TEXT, modset TEXT NOT NULL DEFAULT '');
        CREATE TABLE IF NOT EXISTS seats(code TEXT REFERENCES rooms, seat INTEGER, uid INTEGER REFERENCES users,
            active INTEGER DEFAULT 1, PRIMARY KEY(code,seat));
        CREATE UNIQUE INDEX IF NOT EXISTS one_active_seat ON seats(uid) WHERE active=1;
        CREATE TABLE IF NOT EXISTS challenges(code TEXT REFERENCES rooms, sender INTEGER REFERENCES users,
            target INTEGER REFERENCES users, PRIMARY KEY(code,target));
        """)
        lobby.migrate(db)
        community.migrate(db)
        chat.migrate(db)
        chat.clean(db, int(time.time()))
        # Give everyone a full reconnection window after a server restart.
        db.execute("""UPDATE seats SET active_at=? WHERE active AND uid IS NOT NULL
                      AND code IN (SELECT code FROM rooms WHERE auto_play AND status='playing')""",
                   (int(time.time()),))
    password = os.getenv("MAHJONG_ADMIN_PASSWORD")
    if password:
        return password
    file = DATA / "admin-password"
    if not file.exists():
        with open(file, "x", encoding="utf8", opener=lambda p,f: os.open(p, f, 0o600)) as out:
            out.write(secrets.token_urlsafe(24))
    return file.read_text().strip()


def issue_invite(db):
    code = secrets.token_hex(8).upper()
    db.execute("INSERT INTO invites(code) VALUES(?)", (code,))
    return code


def credentials(db, route, body):
    name = field(body,"name",20)
    password = field(body,"password",128,strip=False)
    if route == "register":
        if not re.fullmatch(r"[\w-]{2,20}", name) or len(password) < 8:
            raise Rejected("用户名需 2–20 个汉字、字母、数字、下划线或短横线，密码至少 8 位")
        code = field(body,"invite",32).upper()
        if not db.execute("SELECT 1 FROM invites WHERE code=? AND used_by IS NULL",(code,)).fetchone():
            raise Rejected("邀请码无效或已使用")
        if db.execute("SELECT 1 FROM users WHERE name=?",(name,)).fetchone():
            raise Rejected("用户名已存在")
        salt = secrets.token_bytes(16)
        uid = db.execute("INSERT INTO users(name,salt,password) VALUES(?,?,?)",
                         (name,salt,password_hash(password,salt))).lastrowid
        db.execute("UPDATE invites SET used_by=? WHERE code=?",(uid,code))
        db.execute("UPDATE users SET avatar=? WHERE id=?", ((uid-1)%12,uid))
    else:
        user = db.execute("SELECT * FROM users WHERE name=?", (name,)).fetchone()
        digest = password_hash(password, user["salt"] if user else bytes(16))
        if not user or not hmac.compare_digest(digest,user["password"]):
            raise Rejected("用户名或密码错误",401)
        uid = user["id"]
    token = secrets.token_urlsafe(32)
    db.execute("DELETE FROM sessions WHERE expires<=?", (time.time(),))
    db.execute("INSERT INTO sessions(token,uid,expires,seen) VALUES(?,?,?,?)", (token_key(token),uid,int(time.time())+7*86400,int(time.time())))
    return {"token":token}


def token_key(token):
    return hashlib.sha256(token.encode()).hexdigest()


def identify(db, token):
    row = db.execute("SELECT uid FROM sessions WHERE token=? AND expires>?",(token_key(token),time.time())).fetchone()
    if not row:
        raise Rejected("请重新登录",401)
    return row[0]


def dashboard(db, uid, modset="", known=None):
    user = dict(db.execute("SELECT name,points,avatar,quiet FROM users WHERE id=?", (uid,)).fetchone())
    friends = community.roster(db, uid)
    challenges = community.invitations(db, uid)
    blocked = [r[0] for r in db.execute("SELECT name FROM blocks JOIN users ON users.id=other WHERE uid=?", (uid,))]
    room = lobby.summary(db,uid)
    info = None
    if room:
        info = lobby.room_info(db, room)
        if room["modset"]:
            info["modset"] = room["modset"]
            info["incompatible"] = modset != room["modset"]
        visible = room["has_game"] and not info.get("incompatible")
        if visible and known == [room["code"],room["seat"],room["rev"]]:
            info["same_game"] = True
        elif visible:
            views = json.loads(db.execute("SELECT views FROM rooms WHERE code=?", (room["code"],)).fetchone()[0])
            game = views[room["seat"]]
            if game["stage"] == "play" and "seat_cards" not in game:
                # Older saved views carry the same public picks on each owner's board.
                game["seat_cards"] = [v["cards"] if "cards" in v else [v["card"]] for v in views]
            info["game"] = game
    return {"user":user,"friends":friends,"challenges":challenges,"room":info,"blocked":blocked,
            "lobby_api":1,"auto_play_api":1,"watch_api":1,"augment_api":1,"character_api":1,"bot_level_api":1}


def watch(db, uid, body):
    """Check admission on every poll, including unchanged versions."""
    code = field(body, "code", 6)
    room = db.execute("""SELECT code,title,rev,audience FROM rooms
        WHERE code=? AND status='playing' AND managed=1 AND allow_watch=1
        AND private=0 AND pin_hash IS NULL AND audience IS NOT NULL
        AND NOT EXISTS(SELECT 1 FROM removals WHERE code=? AND uid=? AND until_ts>?)
        AND NOT EXISTS(SELECT 1 FROM seats WHERE uid=? AND active=1)""",
        (code, code, uid, int(time.time()), uid)).fetchone()
    if not room:
        raise Rejected("本桌暂不可观战", 403)
    players = members(db, code)
    if any(community.blocked(db, uid, p["uid"]) for p in players if p["uid"] is not None):
        raise Rejected("本桌暂不可观战", 403)
    result = {"code":code, "rev":room["rev"]}
    if body.get("rev") != room["rev"]:
        result["title"] = room["title"]
        result["players"] = [{k:p[k] for k in ("name","avatar","is_bot")} for p in players]
        result["table"] = json.loads(room["audience"])
    return result


def requested_modset(body):
    if body.get("modded") is not True:
        return ""
    catalog = engine.run({"catalog":True})
    if catalog["errors"]:
        raise Rejected("服务端扩展包加载失败，请联系房主检查配置")
    if not catalog["signature"]:
        raise Rejected("服务端尚未安装扩展包")
    require_modset(catalog["signature"],body)
    return catalog["signature"]


def _awaiting_delegate(views, players):
    delegated = {p["seat"] for p in players if p["delegated"]}
    if not delegated:
        return False
    stage = views[0]["stage"]
    if stage == "characters":
        # Only fill missing roles after all connected humans have picked.
        return any(not views[i]["character"] for i in delegated) and all(
            p["is_bot"] or p["delegated"] or views[p["seat"]]["character"] for p in players)
    if stage == "draft":
        return any(views[i]["offers"] for i in delegated)
    if stage == "between":
        return any(not views[i]["confirmed"] for i in delegated)
    if stage == "play":
        if any(v["claims"] for v in views):
            return any(views[i]["claims"] for i in delegated)
        return views[0]["actor"] in delegated
    return False


def _automated(players):
    return [p["seat"] for p in players if p["is_bot"] or p["delegated"]]


def pulse(db, uid, token, body):
    """Only a seated human's own heartbeat can resume a stalled table."""
    now = int(time.time())
    db.execute("UPDATE sessions SET seen=? WHERE token=?", (now, token_key(token)))
    info = lobby.summary(db, uid)
    if info and info["auto_play"] and info["status"]=="playing":
        code = info["code"]
        db.execute("UPDATE seats SET active_at=? WHERE code=? AND uid=?", (now, code, uid))
        players = members(db, code)
        if any(p["delegated"] for p in players) and (not info["modset"] or info["modset"]==body.get("modset")):
            room = active(db, uid)
            views = json.loads(room["views"])
            if _awaiting_delegate(views, players):
                result = engine.run({"state":room["state"], "resume_bots":True, "bots":_automated(players),
                                     "modset":room["modset"], "publish":bool(room["allow_watch"])})
                _store_result(db, room, players, views, result)
    online = db.execute("SELECT count(DISTINCT uid) FROM sessions WHERE seen>=? AND expires>?",
                        (now-lobby.ONLINE_WINDOW,now)).fetchone()[0]
    return {"now":now, "online":online}


def room_action(db, uid, route, body):
    room = active(db,uid)
    _apply_action(db, uid, room, route, body)
    if route != "move":
        chat.room_change(db, uid, route, body, room)


def _apply_action(db, uid, room, route, body):
    if route in ("create", "join", "quick"):
        if room:
            raise Rejected("请先退出当前房间")
        if route == "join" and "invitation" in body:
            community.check_invitation(db, uid, body)
        lobby.enter(db, uid, route, body, requested_modset(body) if route == "create" else "")
        return
    if not room or body.get("code") != room["code"]:
        raise Rejected("房间已变更",409)
    code, status = room["code"], room["status"]
    if route in lobby.ROOM_ROUTES:
        lobby.manage(db, uid, room, route, body)
        return
    previous_views = json.loads(room["views"]) if room["views"] else []
    oldest = room["rev"]
    if route == "move" and previous_views:
        oldest = previous_views[room["seat"]].get("input_rev", oldest)
    revision = body.get("rev")
    if type(revision) is not int or not oldest <= revision <= room["rev"]:
        raise Rejected("牌桌已更新，请重新选择",409)
    if room["auto_play"] and route=="move":
        db.execute("UPDATE seats SET active_at=? WHERE code=? AND uid=?", (int(time.time()),code,uid))
    players = members(db,code)
    host = room_host(db,code)
    if route == "end_match":
        if status != "playing" or uid != host["uid"]:
            raise Rejected("只有房主可以提前结束进行中的对局", 403)
        # The engine records a delta only after a hand has fully settled.
        history = previous_views[0]["history"]
        if not room["modset"]:
            db.executemany("UPDATE users SET points=points+? WHERE id=?",
                           [(sum(hand["delta"][p["seat"]] for hand in history), p["uid"])
                            for p in players if not p["is_bot"]])
        community.save_result(db, room, players, history, True)
        lobby.reset(db, code)
        return
    require_modset(room["modset"],body)
    bots = _automated(players)
    if route == "start":
        if status != "waiting" or len(players)!=4 or host["uid"]!=uid:
            raise Rejected("需坐满四人，由房主开局")
        characters, bot_level = lobby.start_options(room, players, host, body)
        if room["auto_play"]:
            db.execute("UPDATE seats SET active_at=? WHERE code=? AND uid IS NOT NULL", (int(time.time()),code))
        result = engine.run({"names":[p["name"] for p in players],"bots":bots,"modset":room["modset"],
                             "characters":characters,"bot_level":bot_level,"publish":bool(room["allow_watch"])})
        db.execute("DELETE FROM challenges WHERE code=?", (code,))
    elif route == "move" and status == "playing":
        action = body.get("action")
        if not isinstance(action,dict) or not isinstance(action.get("op"),str):
            raise Rejected("无效操作")
        for key in ("value","extra","card"):
            value = action.get(key,-1)
            card_id = ((key == "value" and action["op"] in {"pick", "redraft", "replace"}) or
                       (key == "card" and action["op"] in {"item", "probe", "pledge"}))
            maximum = 100000 + 0x0fffffff if card_id and room["modset"] else 1000000
            if type(value) is not int or not -1000000 <= value <= maximum:
                raise Rejected("无效选项")
        tiles = action.get("tiles",[])
        if not isinstance(tiles,list) or len(tiles)>7 or any(type(t) is not int or not 0<=t<=33 for t in tiles):
            raise Rejected("无效牌面")
        result = engine.run({"state":room["state"],"seat":room["seat"],"action":action,
                             "bots":bots,"modset":room["modset"],"publish":bool(room["allow_watch"])})
    else:
        raise Rejected("当前无法执行此操作")
    _store_result(db, room, players, previous_views, result)


def _store_result(db, room, players, previous_views, result):
    if "error" in result:
        raise Rejected(result["error"])
    code = room["code"]
    # Keep independent selections valid until the player's private decision changes.
    for seat, view in enumerate(result["views"]):
        oldest = room["rev"] + 1
        recent = view.pop("events", [])
        for event in recent:
            event["rev"] = oldest
        backlog = []
        if previous_views:
            prior = previous_views[seat].copy()
            backlog = prior.pop("events", [])
            prior_rev = prior.pop("input_rev", room["rev"])
            current = view.copy()
            prior.pop("ready", None)
            current.pop("ready", None)
            if prior == current:
                oldest = prior_rev
        # Retain brief gaps between polls without invalidating an independent decision.
        view["events"] = (backlog + recent)[-max(32,len(recent)):] if view["stage"] not in ("characters","draft") else []
        view["input_rev"] = oldest
    finished = result["stage"]=="finished"
    audience = json.dumps(result["audience"]) if room["allow_watch"] and "audience" in result else None
    db.execute("UPDATE rooms SET state=?, views=?, rev=rev+1,status=?,hand=?,audience=? WHERE code=?",
               (result["state"],json.dumps(result["views"],ensure_ascii=False),"finished" if finished else "playing",
                result["views"][0]["number"],audience,code))
    if finished:
        community.save_result(db, room, players, result["views"][0]["history"], False)
    if finished and not room["modset"]:
        db.executemany("UPDATE users SET points=points+? WHERE id=?",
                       [(result["scores"][p["seat"]],p["uid"]) for p in players if not p["is_bot"]])
