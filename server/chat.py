"""Bounded channel history, delivery receipts and moderation. No game state here."""
import re
import time

import community
from lobby import Rejected, field, plain_text

ROUTES = {"feed", "send", "recruit", "report"}
WORLD = "world"
PUBLIC_AGE = 7 * 86400
PRIVATE_AGE = 30 * 86400


def migrate(db):
    db.executescript("""
        CREATE TABLE IF NOT EXISTS messages(
            id INTEGER PRIMARY KEY AUTOINCREMENT, scope TEXT NOT NULL,
            sender INTEGER REFERENCES users, kind TEXT NOT NULL, text TEXT NOT NULL,
            created INTEGER NOT NULL, recruit TEXT, nonce TEXT, UNIQUE(sender,nonce));
        CREATE INDEX IF NOT EXISTS messages_by_scope ON messages(scope,id);
        CREATE INDEX IF NOT EXISTS messages_by_user ON messages(sender,created);
        CREATE INDEX IF NOT EXISTS message_expiry ON messages(created);
        CREATE INDEX IF NOT EXISTS open_adverts ON messages(recruit) WHERE recruit IS NOT NULL;
        CREATE TABLE IF NOT EXISTS receipts(
            uid INTEGER REFERENCES users, scope TEXT NOT NULL, upto INTEGER NOT NULL, PRIMARY KEY(uid,scope));
        CREATE TABLE IF NOT EXISTS reports(
            id INTEGER PRIMARY KEY, reporter INTEGER REFERENCES users, author INTEGER REFERENCES users,
            message INTEGER, excerpt TEXT, created INTEGER, resolved INTEGER DEFAULT 0, UNIQUE(reporter,message));
    """)


def seat(db, uid):
    return db.execute("""SELECT r.code,r.private,r.status,r.modset,r.host_uid FROM seats s JOIN rooms r USING(code)
                         WHERE s.active AND s.uid=?""", (uid,)).fetchone()


def direct(uid, other):
    return f"dm/{min(uid,other)}/{max(uid,other)}"


def scope_for(db, uid, body):
    channel = body.get("channel")
    if channel == WORLD:
        return WORLD
    if channel == "room":
        room = seat(db, uid)
        if not room or room["code"] != field(body, "code", 6):
            raise Rejected("你已不在这个房间", 403)
        return "room/"+room["code"]
    if channel == "private":
        other = community.person(db, field(body, "name", 20))["id"]
        link = community.friendship(db, uid, other)
        if not link or not link["accepted"] or community.blocked(db, uid, other):
            raise Rejected("仅好友之间可以私聊", 403)
        room = seat(db, uid)
        if room and room["status"] == "playing" and not room["modset"]:
            peer = seat(db, other)
            if peer and room["code"] == peer["code"]:
                raise Rejected("计分对局中请使用房间频道", 403)
        return direct(uid, other)
    raise Rejected("无效的聊天频道")


def sequence(body, key):
    n = body.get(key, 0)
    if type(n) is not int or n < 0 or n >= 2**53:
        raise Rejected("消息编号无效")
    return n


def system(db, code, text):
    db.execute("""INSERT INTO messages(scope,kind,text,created) VALUES(?,'system',?,?)""",
               ("room/"+code, text, int(time.time())))


def withdraw(db, code):
    db.execute("UPDATE messages SET recruit=NULL WHERE recruit=?", (code,))


def clean(db, now):
    db.execute("""DELETE FROM messages WHERE created<? OR
                  (created<? AND scope NOT LIKE 'dm/%')""", (now-PRIVATE_AGE, now-PUBLIC_AGE))
    db.execute("DELETE FROM receipts WHERE NOT EXISTS(SELECT 1 FROM messages m WHERE m.scope=receipts.scope)")
    db.execute("DELETE FROM reports WHERE resolved=1 AND created<?", (now-30*86400,))
    db.execute("DELETE FROM removals WHERE until_ts<=?", (now,))
    db.execute("DELETE FROM challenges WHERE expires<=?", (now,))
    db.execute("DELETE FROM last_invite WHERE sent<?", (now-60,))


def post(db, uid, route, body):
    scope = scope_for(db, uid, body)
    now = int(time.time())
    nonce = field(body, "nonce", 64)
    if not re.fullmatch("[a-zA-Z0-9_-]{6,64}", nonce):
        raise Rejected("无效的发送编号")
    if db.execute("SELECT 1 FROM messages WHERE sender=? AND nonce=?", (uid, nonce)).fetchone():
        return
    if db.execute("SELECT 1 FROM users WHERE id=? AND muted_until>?", (uid, now)).fetchone():
        raise Rejected("账号正在禁言中", 403)
    recruit = None
    if route == "recruit":
        room = seat(db, uid)
        if not room or scope != WORLD or room["private"] or room["status"] != "waiting" or (
                room["code"] != field(body, "code", 6) or room["host_uid"] != uid):
            raise Rejected("只有公开房的房主可以招募牌友", 403)
        recruit = room["code"]
        if db.execute("SELECT count(*) FROM seats WHERE code=?", (recruit,)).fetchone()[0] >= 4:
            raise Rejected("房间已满")
        if db.execute("SELECT 1 FROM messages WHERE sender=? AND kind='recruit' AND created>?",
                      (uid, now-30)).fetchone():
            raise Rejected("每 30 秒只能招募一次", 429)
        withdraw(db, recruit)
        kind, text = "recruit", "邀请牌友入座"
    elif "sticker" in body:
        n = body["sticker"]
        if type(n) is not int or not 0 <= n < 32:
            raise Rejected("无效的表情")
        kind, text = "sticker", str(n)
    else:
        kind, text = "text", plain_text(body.get("text"), 160)
    recent = db.execute("SELECT scope,kind,text FROM messages WHERE sender=? AND created>?", (uid, now-5)).fetchall()
    if len(recent) >= 5 or any(tuple(r) == (scope, kind, text) for r in recent):
        raise Rejected("发送太频繁，请稍后重试", 429)
    db.execute("""INSERT INTO messages(scope,sender,kind,text,created,recruit,nonce)
                  VALUES(?,?,?,?,?,?,?)""", (scope, uid, kind, text, now, recruit, nonce))


def unread(db, uid, now):
    # A conversation remains in the list after it has been read. Messages
    # with a former friend do not appear in counts or previews.
    row = seat(db, uid)
    room_key = "room/"+row["code"] if row else ""
    inbox = {"world": 0, "room": 0, "private": 0, "threads": []}
    scopes = db.execute("""WITH peers AS (
            SELECT CASE sender WHEN :uid THEN target ELSE sender END AS peer
            FROM friends WHERE accepted AND (sender=:uid OR target=:uid)
        ), allowed(scope,peer,since) AS (
            SELECT 'world',NULL,:public_after UNION ALL SELECT :room,NULL,:public_after UNION ALL
            SELECT 'dm/'||min(:uid,peer)||'/'||max(:uid,peer),peer,:private_after FROM peers
        )
        SELECT a.scope,u.name,u.avatar,
            (SELECT max(id) FROM messages WHERE scope=a.scope AND created>=a.since) AS last,
            (SELECT count(*) FROM (SELECT m.id FROM messages m
                WHERE m.scope=a.scope AND m.created>=a.since AND m.id>coalesce(r.upto,0) AND m.sender IS NOT :uid
                AND NOT EXISTS(SELECT 1 FROM blocks b WHERE
                    (b.uid=:uid AND b.other=m.sender) OR (b.uid=m.sender AND b.other=:uid))
                LIMIT 100)) AS unread
        FROM allowed a LEFT JOIN receipts r ON r.uid=:uid AND r.scope=a.scope
            LEFT JOIN users u ON u.id=a.peer ORDER BY last DESC""",
        {"uid":uid, "room":room_key, "public_after":now-PUBLIC_AGE, "private_after":now-PRIVATE_AGE})
    for item in scopes:
        if item["scope"] == WORLD:
            inbox["world"] = item["unread"]
        elif item["scope"] == room_key:
            inbox["room"] = item["unread"]
        elif item["last"]:
            inbox["private"] += item["unread"]
            inbox["threads"].append({"name":item["name"], "avatar":item["avatar"], "unread":item["unread"]})
    return inbox


def dispatch(db, uid, route, body):
    if route in ("send", "recruit"):
        post(db, uid, route, body)
        return {"ok":True}
    # Expiration must also hold on a quiet server between cleanup passes.
    now = int(time.time())
    since = now - (PRIVATE_AGE if body.get("channel") == "private" else PUBLIC_AGE)
    if route == "report":
        scope = scope_for(db, uid, body)
        mid = sequence(body, "id")
        row = db.execute("""SELECT sender,kind,text FROM messages WHERE scope=? AND id=?
                            AND sender IS NOT NULL AND sender!=? AND created>=?""", (scope, mid, uid, since)).fetchone()
        if not row:
            raise Rejected("无法举报此消息", 403)
        db.execute("""INSERT OR IGNORE INTO reports(reporter,author,message,excerpt,created)
                      VALUES(?,?,?,?,?)""", (uid,row["sender"],mid,
                      row["text"] if row["kind"] != "sticker" else "[表情]",int(time.time())))
        return {"ok":True}
    messages = []
    live = []
    if body.get("channel"):
        scope = scope_for(db, uid, body)
        after = sequence(body, "after")
        ack = sequence(body, "ack")
        if ack and db.execute("SELECT 1 FROM messages WHERE scope=? AND id=? AND created>=?", (scope, ack, since)).fetchone():
            db.execute("""INSERT INTO receipts(uid,scope,upto) VALUES(?,?,?)
                          ON CONFLICT(uid,scope) DO UPDATE SET upto=max(receipts.upto,excluded.upto)""",
                       (uid, scope, ack))
        rows = db.execute("""SELECT m.id,m.kind,m.text,m.created,coalesce(u.name,'茶楼') AS name,
                u.avatar,r.code AS recruit,r.title,r.pin_hash IS NOT NULL AS locked
                ,(SELECT count(*) FROM seats WHERE code=r.code AND active) AS taken,r.characters,
                r.modset!='' AS modded
            FROM messages m LEFT JOIN users u ON u.id=m.sender
            LEFT JOIN rooms r ON r.code=m.recruit AND r.status='waiting' AND r.private=0
            WHERE m.scope=? AND m.id>? AND m.created>=? AND NOT EXISTS (
                SELECT 1 FROM blocks b WHERE (b.uid=? AND b.other=m.sender) OR (b.uid=m.sender AND b.other=?))
            ORDER BY m.id DESC LIMIT 100""", (scope, after, since, uid, uid))
        messages = [dict(r) for r in rows][::-1]
        if scope == WORLD and "first_ad" in body:
            # A full room or revoked advertisement can change without a new message.
            first = sequence(body,"first_ad")
            live = [dict(r) for r in db.execute("""SELECT m.id,count(s.seat) AS taken FROM messages m
                    JOIN rooms r ON r.code=m.recruit JOIN seats s ON s.code=r.code AND s.active
                    WHERE m.id BETWEEN ? AND ? AND m.scope='world' AND m.created>=? AND r.status='waiting' AND NOT r.private
                    GROUP BY m.id HAVING count(s.seat)<4""", (first, after, since))]
    return {"messages":messages, "live":live, "unread":unread(db, uid, now)}


def room_change(db, uid, route, body, before):
    if route == "disband":
        withdraw(db, body["code"])
        return
    current = seat(db, uid)
    code = current["code"] if current else body["code"]
    if route in ("rematch", "leave") and before and before["status"] == "finished":
        if db.execute("SELECT status FROM rooms WHERE code=?", (code,)).fetchone()[0] == "waiting":
            system(db, code, "大家已回到原桌，可以重新准备")
        return
    name = db.execute("SELECT name FROM users WHERE id=?", (uid,)).fetchone()[0]
    action = {"create":"创建了房间", "join":"加入了房间", "quick":"加入了房间",
              "settings":"更新了房间设置", "leave":"离开了房间", "kick":"移出了一位牌友",
              "transfer":"转让了房主", "add_bot":"添加了人机", "remove_bot":"移除了人机",
              "start":"开始了五局对战", "end_match":"提前结束了对局",
              "ready":"已准备" if body.get("ready") else "取消了准备"}.get(route)
    if action:
        system(db, code, name+" "+action)
    if route in ("settings", "leave", "transfer", "start") or (
            route in ("add_bot", "join", "quick") and
            db.execute("SELECT count(*) FROM seats WHERE code=?", (code,)).fetchone()[0] == 4):
        withdraw(db, code)
