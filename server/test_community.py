import unittest

import service
from test_lobby import LobbyCase


class SocialTests(LobbyCase):
    def setUp(self):
        super().setUp()
        self.accounts(3)
        self.post(0, "friend", name="茶客1")
        self.post(1, "friend", name="茶客0")

    def test_invitations(self):
        room = self.post(0, "create", title="春日牌局", private=True, room_password="3281")["room"]
        code = room["code"]
        profile = self.post(1, "state")["friends"][0]
        self.assertIsNone(profile["room_code"])
        self.assertEqual(profile["presence"], "waiting")
        with self.rejected():
            self.post(0, "challenge", code=code, name="茶客2")
        self.post(0, "challenge", code=code, name="茶客1")
        with self.rejected():
            self.post(0, "challenge", code=code, name="茶客1")
        letter = self.post(1, "state")["challenges"][0]
        self.assertTrue(letter["locked"])
        self.assertNotIn("3281", letter.values())
        token = letter["invitation"]
        with self.rejected():
            self.post(2, "join", code=code, invitation=token, room_password="3281")
        with self.rejected():
            self.post(1, "join", code=code, invitation=token)
        with service.database(True) as db:
            db.execute("UPDATE challenges SET expires=1")
        self.assertFalse(self.post(1, "state")["challenges"])
        with self.rejected():
            self.post(1, "join", code=code, invitation=token, room_password="3281")
        with service.database(True) as db:
            db.execute("DELETE FROM last_invite")
        self.post(0, "challenge", code=code, name="茶客1")
        new_token = self.post(1, "state")["challenges"][0]["invitation"]
        with self.rejected():
            self.post(1, "dismiss", code=code, invitation=token)
        self.assertFalse(self.post(1, "dismiss", code=code, invitation=new_token)["challenges"])

    def test_presence_preferences_and_blocks(self):
        room = self.post(0, "create", title="春日牌局")["room"]
        self.assertTrue(self.rooms(1)[0]["friend"])
        self.assertEqual(self.post(1, "state")["friends"][0]["room_code"], room["code"])
        with self.rejected():
            self.post(1, "preferences", avatar=12)
        self.post(1, "preferences", quiet=True, avatar=11)
        self.assertEqual(self.post(0, "profile", name="茶客1")["avatar"], 11)
        self.assertEqual(len(self.post(2, "ranking")["ranking"]), 3)
        with self.rejected():
            self.post(0, "challenge", code=room["code"], name="茶客1")
        self.post(1, "preferences", quiet=False)
        self.post(0, "challenge", code=room["code"], name="茶客1")
        state = self.post(1, "block", name="茶客0")
        self.assertFalse(state["challenges"] or state["friends"])
        self.assertEqual(state["blocked"], ["茶客0"])
        self.assertFalse(self.post(0, "state")["friends"])
        with self.rejected():
            self.post(0, "friend", name="茶客1")
        self.post(1, "unblock", name="茶客0")
        self.post(0, "friend", name="茶客1")
        self.post(1, "friend", name="茶客0")
        self.post(1, "unfriend", name="茶客0")
        self.assertFalse(self.post(0, "state")["friends"])


if __name__ == "__main__":
    unittest.main()
