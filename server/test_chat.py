"""Exercise channel isolation and moderation against the real HTTP handler."""
import base64
import unittest
from urllib.parse import urlencode
from urllib.request import Request, urlopen
import service
from test_lobby import LobbyCase


class Chat(LobbyCase):
    def setUp(self):
        super().setUp()
        self.accounts(3)
        self.room = self.post(0, "create", title="清风入竹")["room"]
        self.code = self.room["code"]
        self.post(0, "friend", name="茶客1")
        self.post(1, "friend", name="茶客0")
        self.counter = 0

    def say(self, who, channel, text, **params):
        self.counter += 1
        self.post(who, "send", channel=channel, text=text, nonce="note_%d" % self.counter, **params)

    def test_channels_and_receipts(self):
        self.say(0,"world","一起打牌吧")
        self.say(0,"room","明天见",code=self.code)
        self.say(0,"private","单独聊",name="茶客1")
        world = self.post(2,"feed",channel="world")
        self.assertEqual([m["text"] for m in world["messages"]],["一起打牌吧"])
        self.assertEqual(world["unread"]["world"],1)
        self.assertEqual(world["unread"]["private"],0)
        with self.rejected():
            self.post(2,"feed",channel="room",code=self.code)
        with self.rejected():
            self.say(2,"private","hi",name="茶客0")
        with self.rejected():
            self.post(2,"feed",channel="private",name="茶客1")
        dm = self.post(1,"feed",channel="private",name="茶客0")
        self.assertEqual(dm["messages"][0]["text"],"单独聊")
        self.assertEqual(dm["unread"]["threads"][0]["unread"],1)
        message_id = dm["messages"][0]["id"]
        read = self.post(1,"feed",channel="private",name="茶客0",after=message_id,ack=message_id)
        self.assertEqual(read["messages"],[])
        self.assertEqual(read["unread"]["private"],0)
        self.post(1,"join",code=self.code)
        self.assertIn("明天见", [m["text"] for m in self.post(1,"feed",channel="room",code=self.code)["messages"]])
        self.post(1,"leave",code=self.code)
        with self.rejected():
            self.say(1,"room","已退桌",code=self.code)
        self.post(1,"block", name="茶客0")
        self.assertFalse(self.post(1,"feed",channel="world")["messages"])
        with self.rejected():
            self.post(1,"feed",channel="private",name="茶客0")

    def test_recruit_and_fair_play(self):
        self.post(0,"recruit",channel="world",code=self.code,nonce="invite_1")
        message = self.post(2,"feed",channel="world")["messages"][0]
        self.assertEqual(message["recruit"], self.code)
        r = self.post(1,"join",code=self.code)["room"]
        self.assertEqual(self.post(2,"feed",channel="world",first_ad=message["id"],
                                  after=message["id"])["live"],[{"id":message["id"],"taken":2}])
        with self.rejected():
            self.post(1,"recruit",channel="world",code=self.code,nonce="invite_2")
        for _ in range(2):
            r = self.act(0,"add_bot",r)
        message = self.post(2,"feed",channel="world")["messages"][0]
        self.assertIsNone(message["recruit"])
        self.assertEqual(self.post(2,"feed",channel="world",first_ad=message["id"],
                                  after=message["id"])["live"],[])
        r = self.act(1,"ready",r,ready=True)
        r = self.act(0,"start",r)
        with self.rejected():
            self.say(1,"private","test",name="茶客0")
        with self.rejected():
            self.post(0,"feed",channel="private",name="茶客1")
        self.say(1,"room","好牌！",code=self.code)
        self.assertEqual(self.post(0,"state")["room"]["rev"],r["rev"])
        self.act(0,"end_match",r)
        self.say(1,"private","test",name="茶客0")

    def test_character_stickers(self):
        for n in (16, 31):
            self.post(0,"send",channel="world",nonce=f"emote_{n}",sticker=n)
        items = self.post(1,"feed",channel="world")["messages"]
        self.assertEqual([(m["kind"], m["text"]) for m in items], [("sticker","16"), ("sticker","31")])

    def test_offline_history_and_limits(self):
        self.post(1,"logout")
        self.say(0,"private","离线留言",name="茶客1")
        self.tokens[1] = self.api(1,"login",name="茶客1",password="test-password")["token"]
        self.assertEqual(self.post(1,"feed")["unread"]["private"],1)
        for text in ("  ", "1"*161, "bad\ntext"):
            with self.rejected():
                self.say(0,"world",text)
        self.post(0,"send",channel="world",nonce="retry_00",sticker=8)
        self.post(0,"send",channel="world",nonce="retry_00",sticker=8)
        self.assertEqual(len(self.post(1,"feed",channel="world")["messages"]),1)
        with self.rejected():
            self.post(0,"send",channel="world",nonce="retry_01",sticker=32)
        self.say(0,"world","你好")
        with self.rejected():
            self.say(0,"world","你好")
        self.say(0,"world","晚安")
        self.say(0,"world","再见")
        with self.rejected():
            self.say(0,"world","刷屏")

    def test_expiration_without_new_messages(self):
        self.post(1, "join", code=self.code)
        self.say(0, "world", "很久以前")
        self.say(0, "room", "上周的牌局", code=self.code)
        self.say(0, "private", "上周的私聊", name="茶客1")
        mid = self.post(1, "feed", channel="world")["messages"][0]["id"]
        with service.database(True) as db:
            db.execute("UPDATE messages SET created=created-8*86400")
        world = self.post(1, "feed", channel="world")
        self.assertFalse(world["messages"])
        self.assertFalse(world["unread"]["world"])
        self.assertFalse(world["unread"]["room"])
        self.assertFalse(self.post(1, "feed", channel="room", code=self.code)["messages"])
        with self.rejected():
            self.post(1, "report", channel="world", id=mid)
        dm = self.post(1, "feed", channel="private", name="茶客0")
        self.assertEqual(dm["unread"]["private"], 1)
        self.assertEqual(dm["messages"][0]["text"], "上周的私聊")
        with service.database(True) as db:
            db.execute("UPDATE messages SET created=created-23*86400")
        dm = self.post(1, "feed", channel="private", name="茶客0")
        self.assertFalse(dm["messages"])
        self.assertFalse(dm["unread"]["threads"])
        self.assertFalse(dm["unread"]["private"])
        self.post(1, "pulse")
        with service.database() as db:
            self.assertEqual(db.execute("SELECT count(*) FROM messages").fetchone()[0], 0)

    def test_moderation(self):
        self.say(1,"private","<script>特别消息</script>",name="茶客0")
        post = self.post(0,"feed",channel="private",name="茶客1")["messages"][0]
        with self.rejected():
            self.post(2,"report",channel="world",id=post["id"])
        self.post(0,"report",channel="private",name="茶客1",id=post["id"])
        auth = base64.b64encode(("admin:"+self.http.password).encode()).decode()

        def admin(path, code):
            req = Request(self.url+"/admin/"+path, data=urlencode({"csrf":self.http.csrf,"code":code}).encode(),
                          headers={"Authorization":"Basic "+auth})
            with urlopen(req) as resp:
                return resp.read().decode()
        page = admin("invite","")
        self.assertIn("&lt;script&gt;特别消息",page)
        self.assertNotIn("<script>",page)
        with service.database() as db:
            rid, author = db.execute("SELECT id,author FROM reports").fetchone()
        admin("mute",rid)
        with self.rejected():
            self.say(1,"world","无法发送")
        admin("unmute",author)
        self.say(1,"world","解除禁言")


if __name__ == "__main__":
    unittest.main()
