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

DATA = Path(os.getenv("MAHJONG_DATA", Path(__file__).resolve().parent / "data"))
engine = Engine()


class Rejected(Exception):
    def __init__(self, message, status=400):
        super().__init__(message)
        self.status = status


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
        if "modset" not in {r["name"] for r in db.execute("PRAGMA table_info(rooms)")}:
            db.execute("ALTER TABLE rooms ADD COLUMN modset TEXT NOT NULL DEFAULT ''")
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


def password_hash(password, salt):
    return hashlib.pbkdf2_hmac("sha256", password.encode(), salt, 350000)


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
    else:
        user = db.execute("SELECT * FROM users WHERE name=?", (name,)).fetchone()
        digest = password_hash(password, user["salt"] if user else bytes(16))
        if not user or not hmac.compare_digest(digest,user["password"]):
            raise Rejected("用户名或密码错误",401)
        uid = user["id"]
    token = secrets.token_urlsafe(32)
    db.execute("DELETE FROM sessions WHERE expires<=?", (time.time(),))
    db.execute("INSERT INTO sessions VALUES(?,?,?)", (token_key(token),uid,int(time.time())+7*86400))
    return {"token":token}


def token_key(token):
    return hashlib.sha256(token.encode()).hexdigest()


def identify(db, token):
    row = db.execute("SELECT uid FROM sessions WHERE token=? AND expires>?",(token_key(token),time.time())).fetchone()
    if not row:
        raise Rejected("请重新登录",401)
    return row[0]


def field(body, key, limit, strip=True):
    value = body.get(key)
    if not isinstance(value,str) or not value or len(value)>limit:
        raise Rejected("请检查输入内容")
    return value.strip() if strip else value


def active(db, uid):
    return db.execute("SELECT rooms.*, seats.seat FROM seats JOIN rooms USING(code) WHERE uid=? AND active=1",(uid,)).fetchone()


def members(db, code):
    return [dict(row) for row in db.execute("""SELECT seat, COALESCE(name, '人机 ' || (seat+1)) AS name,
        COALESCE(points, 0) AS points, uid, uid IS NULL AS is_bot FROM seats
        LEFT JOIN users ON users.id=seats.uid WHERE code=? ORDER BY seat""",(code,))]


def room_host(db, code):
    return db.execute("SELECT seat,uid FROM seats WHERE code=? AND uid IS NOT NULL ORDER BY rowid LIMIT 1",
                      (code,)).fetchone()


def dashboard(db, uid, modset=""):
    user = dict(db.execute("SELECT name,points FROM users WHERE id=?", (uid,)).fetchone())
    friends = [dict(row) for row in db.execute("""SELECT name,points,accepted,sender=? AS outgoing
        FROM friends JOIN users ON id=CASE WHEN sender=? THEN target ELSE sender END
        WHERE sender=? OR target=? ORDER BY name""",(uid,uid,uid,uid))]
    challenges = [dict(row) for row in db.execute("""SELECT name,code FROM challenges JOIN rooms USING(code)
        JOIN users ON users.id=challenges.sender WHERE target=? AND rooms.status='waiting'""",(uid,))]
    room = active(db,uid)
    info = None
    if room:
        info = {k:room[k] for k in ("code","seat","status","rev")}
        info["members"] = members(db,room["code"])
        info["host_seat"] = room_host(db,room["code"])["seat"]
        info["can_end_match"] = room["status"] == "playing" and room["seat"] == info["host_seat"]
        if room["modset"]:
            info["modset"] = room["modset"]
            info["incompatible"] = modset != room["modset"]
        if room["views"] and not info.get("incompatible"):
            views = json.loads(room["views"])
            game = views[room["seat"]]
            if game["stage"] == "play" and "seat_cards" not in game:
                # Older saved views carry the same public picks on each owner's board.
                game["seat_cards"] = [v["cards"] if "cards" in v else [v["card"]] for v in views]
            info["game"] = game
    return {"user":user,"friends":friends,"challenges":challenges,"room":info,
            "augment_api":1,"character_api":1,"bot_level_api":1}


def require_modset(required, body):
    if required and required != body.get("modset"):
        raise Rejected("扩展包与房间不一致，请安装相同版本并重启游戏", 412)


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


def room_action(db, uid, route, body):
    room = active(db,uid)
    if route in ("create","join"):
        if room:
            raise Rejected("请先退出当前房间")
        if route == "create":
            while True:
                code = str(secrets.randbelow(900000)+100000)
                if not db.execute("SELECT 1 FROM rooms WHERE code=?", (code,)).fetchone():
                    break
            db.execute("INSERT INTO rooms(code,status,modset) VALUES(?,'waiting',?)",(code,requested_modset(body)))
        else:
            code = field(body,"code",6)
            target = db.execute("SELECT modset FROM rooms WHERE code=? AND status='waiting'",(code,)).fetchone()
            if not target:
                raise Rejected("房间不存在或已经开始")
            require_modset(target["modset"],body)
        taken = {p["seat"] for p in members(db,code)}
        if len(taken)==4:
            raise Rejected("房间已满")
        db.execute("INSERT INTO seats(code,seat,uid) VALUES(?,?,?)",(code,min(set(range(4))-taken),uid))
        db.execute("UPDATE rooms SET rev=rev+1 WHERE code=?", (code,))
        db.execute("DELETE FROM challenges WHERE code=? AND target=?", (code,uid))
        return
    if not room or body.get("code") != room["code"]:
        raise Rejected("房间已变更",409)
    code, status = room["code"], room["status"]
    if route == "leave":
        if status == "playing":
            raise Rejected("对局进行中，重新登录可回到本桌")
        if status == "waiting":
            db.execute("DELETE FROM seats WHERE code=? AND uid=?",(code,uid))
            db.execute("DELETE FROM challenges WHERE code=? AND sender=?",(code,uid))
            db.execute("UPDATE rooms SET rev=rev+1 WHERE code=?", (code,))
            if not any(not p["is_bot"] for p in members(db,code)):
                db.execute("DELETE FROM challenges WHERE code=?", (code,))
                db.execute("DELETE FROM seats WHERE code=?", (code,))
                db.execute("DELETE FROM rooms WHERE code=?", (code,))
        else:
            db.execute("UPDATE seats SET active=0 WHERE code=? AND uid=?",(code,uid))
        return
    previous_views = json.loads(room["views"]) if room["views"] else []
    oldest = room["rev"]
    if route == "move" and previous_views:
        oldest = previous_views[room["seat"]].get("input_rev", oldest)
    revision = body.get("rev")
    if type(revision) is not int or not oldest <= revision <= room["rev"]:
        raise Rejected("牌桌已更新，请重新选择",409)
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
        db.execute("UPDATE rooms SET status='waiting', state=NULL, views=NULL, rev=rev+1 WHERE code=?", (code,))
        return
    require_modset(room["modset"],body)
    if route == "add_bot":
        if status != "waiting" or uid != host["uid"]:
            raise Rejected("只有房主可以在开局前添加人机")
        free = set(range(4)) - {p["seat"] for p in players}
        if not free:
            raise Rejected("房间已满")
        db.execute("INSERT INTO seats(code,seat,uid) VALUES(?,?,NULL)", (code,min(free)))
        db.execute("UPDATE rooms SET rev=rev+1 WHERE code=?", (code,))
        return
    bots = [p["seat"] for p in players if p["is_bot"]]
    if route == "start":
        if status != "waiting" or len(players)!=4 or host["uid"]!=uid:
            raise Rejected("需坐满四人，由首位玩家开局")
        characters = body.get("characters", False)
        if type(characters) is not bool:
            raise Rejected("角色模式设置无效")
        bot_level = body.get("bot_level", 0)
        if type(bot_level) is not int or bot_level not in (0, 1):
            raise Rejected("人机难度设置无效")
        result = engine.run({"names":[p["name"] for p in players],"bots":bots,"modset":room["modset"],
                             "characters":characters,"bot_level":bot_level})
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
                             "bots":bots,"modset":room["modset"]})
    else:
        raise Rejected("当前无法执行此操作")
    if "error" in result:
        raise Rejected(result["error"])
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
    db.execute("UPDATE rooms SET state=?, views=?, rev=rev+1,status=? WHERE code=?",
               (result["state"],json.dumps(result["views"],ensure_ascii=False),"finished" if finished else "playing",code))
    if finished and not room["modset"]:
        db.executemany("UPDATE users SET points=points+? WHERE id=?",
                       [(result["scores"][p["seat"]],p["uid"]) for p in players if not p["is_bot"]])


def social(db, uid, route, body):
    name = field(body,"name",20)
    other = db.execute("SELECT id FROM users WHERE name=?",(name,)).fetchone()
    if not other or other[0]==uid:
        raise Rejected("请选择其他已注册用户")
    target = other[0]
    link = db.execute("SELECT * FROM friends WHERE (sender=? AND target=?) OR (sender=? AND target=?)",
                      (uid,target,target,uid)).fetchone()
    if route == "friend":
        if not link:
            db.execute("INSERT INTO friends(sender,target) VALUES(?,?)",(uid,target))
        elif link["sender"]==target and not link["accepted"]:
            db.execute("UPDATE friends SET accepted=1 WHERE sender=? AND target=?",(target,uid))
        else:
            raise Rejected("已添加或正在等待对方接受")
    elif route == "decline":
        db.execute("DELETE FROM friends WHERE sender=? AND target=? AND accepted=0",(target,uid))
    else:
        room = active(db,uid)
        if not link or not link["accepted"] or not room or room["status"]!="waiting" or room["code"]!=body.get("code"):
            raise Rejected("请在等候中的房间邀请好友")
        if active(db,target):
            raise Rejected("好友已在其他牌桌")
        if len(members(db,room["code"]))==4:
            raise Rejected("房间已满")
        db.execute("INSERT OR REPLACE INTO challenges VALUES(?,?,?)",(room["code"],uid,target))
