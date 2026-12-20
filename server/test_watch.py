"""Spectating is read-only and strictly opt-in. Exercise live JSON, not just the serializer."""
import unittest

from test_lobby import LobbyCase
from test_online import legal_move


class Spectating(LobbyCase):
    def test_visibility_changes_reset_votes(self):
        self.accounts(2)
        for invalid in ({"private": True}, {"room_password":"3210"}, {"allow_watch":"yes"}):
            with self.rejected():
                self.post(0,"create",**{"allow_watch":True, **invalid})
        room = self.post(0,"create")["room"]
        self.assertFalse(room["allow_watch"])
        room = self.post(1,"join",code=room["code"])["room"]
        room = self.act(1,"ready",room,ready=True)
        room = self.act(0,"settings",room,allow_watch=True)
        self.assertFalse(room["members"][1]["ready"])
        self.assertTrue(self.rooms(1)[0]["allow_watch"])
        with self.rejected():
            self.post(0,"watch",code=room["code"])
        room = self.act(0,"settings",room,room_password="2222")
        self.assertFalse(room["allow_watch"])
        with self.rejected():
            self.act(0,"settings",room,allow_watch=True)

    def test_public_projection(self):
        self.accounts(3)
        room = self.post(0,"create",title="观战席",allow_watch=True)["room"]
        code = room["code"]
        for i in range(3):
            room = self.act(0,"add_bot",room)
        with self.rejected():
            self.post(1,"watch",code=code)
        room = self.act(0,"start",room)
        self.assertNotIn("audience",room)
        draft = self.post(1,"watch",code=code)
        self.assertEqual(set(draft),{"table","players","code","title","rev"})
        self.assertEqual(set(draft["table"]),{"stage","number","scores","total_hands"})
        self.assertEqual(set(draft["players"][0]),{"name","is_bot","avatar"})
        for route in ("watch","move","feed"):
            with self.rejected():
                self.post(0 if route=="watch" else 1,route,code=code,channel="room",rev=room["rev"])
        room = self.act(0,"move",room,action={"op":"pick","value":room["game"]["offers"][0]})
        seen = self.post(1,"watch",code=code,rev=draft["rev"])
        table = seen["table"]
        self.assertEqual(set(table),{"stage","number","scores","total_hands","rivers","melds","turn",
                                     "dealer","wall","wildcard","last_river_seat"})
        self.assertIsInstance(table["wall"],int)
        self.assertEqual(table["rivers"], room["game"]["rivers"])
        self.assertEqual(self.post(1,"watch",code=code,rev=seen["rev"]),{"code":code,"rev":seen["rev"]})
        self.post(0,"block",name="茶客1")
        with self.rejected():
            self.post(1,"watch",code=code,rev=seen["rev"])
        room = self.act(0,"move",room,action=legal_move(room["game"]))
        self.assertEqual(self.post(2,"watch",code=code,rev=seen["rev"])["rev"],room["rev"])
        room = self.act(0,"end_match",room)
        with self.rejected():
            self.post(2,"watch",code=code)
        room = self.act(0,"settings",room,private=True)
        self.assertFalse(room["allow_watch"])
        self.act(0,"start",room)
        with self.rejected():
            self.post(2,"watch",code=code)


if __name__ == "__main__":
    unittest.main()
