"""Loopback HTTP tests. Each test owns its database, sessions and referee."""
from concurrent.futures import ThreadPoolExecutor
from urllib.error import HTTPError
import unittest

import service
from test_online import ServiceCase


class LobbyCase(ServiceCase):
    def accounts(self, count):
        for i in range(count):
            with service.database(True) as db:
                code = service.issue_invite(db)
            self.tokens[i] = self.api(i, "register", name=f"茶客{i}", password="test-password",
                                      invite=code)["token"]

    def post(self, who, route, **body):
        return self.api(who, route, lobby_api=1, **body)

    def act(self, who, route, room, **body):
        return self.post(who, route, code=room["code"], rev=room["rev"], **body)["room"]

    def rooms(self, who=0):
        return self.post(who, "lobby")["rooms"]


class PublicRooms(LobbyCase):
    def test_private_and_password(self):
        self.accounts(3)
        with self.rejected():
            self.post(0, "create", room_password="123")
        with self.rejected():
            self.post(0, "create", title="\tno")
        room = self.post(0, "create", title="雨夜听竹", private=True, room_password="aB45")["room"]
        self.assertTrue(room["locked"])
        self.assertFalse(self.rooms(1))
        self.assertNotIn("aB45", str(room))
        key = room["code"]
        with self.rejected():
            self.post(1, "quick")
        room = self.act(0, "settings", room, private=False)
        public = self.rooms(1)[0]
        self.assertEqual((public["host"], public["title"], public["locked"]), ("茶客0", "雨夜听竹", 1))
        self.assertFalse({"pin_salt", "pin_hash", "views", "state", "modset", "members"} & public.keys())
        self.assertNotIn("aB45", str(public))
        with self.rejected():
            self.post(1, "quick")
        with self.rejected():
            self.post(1, "join", code=key)
        with self.rejected():
            self.post(1, "join", code=key, room_password="ab45")
        room = self.post(1, "join", code=key, room_password="aB45")["room"]
        with self.rejected():
            self.act(1, "settings", room, room_password="")
        for i in range(5):
            with self.rejected():
                self.post(2, "join", code=key, room_password="bb45")
        with self.assertRaises(HTTPError) as error:
            self.post(2, "join", code=key, room_password="aB45")
        self.assertEqual(error.exception.code, 429)
        error.exception.close()
        self.act(0, "settings", room, room_password="")
        room = self.post(2, "quick")["room"]
        self.assertEqual((room["locked"], room["code"]), (False, key))

    def test_manage(self):
        self.accounts(3)
        room = self.post(0, "create")["room"]
        key = room["code"]
        self.post(1, "join", code=key)
        room = self.post(2, "join", code=key)["room"]
        room = self.act(0, "add_bot", room)
        self.assertEqual(self.rooms()[0]["bots"], 1)
        for route, seat in [("transfer", 3), ("remove_bot", 2), ("kick", 0), ("kick", 3)]:
            with self.rejected():
                self.act(0, route, room, seat=seat)
        with self.rejected():
            self.act(1, "remove_bot", room, seat=3)
        room = self.act(0, "remove_bot", room, seat=3)
        old = room
        room = self.act(0, "transfer", room, seat=1)
        self.assertEqual(self.rooms()[0]["host"], "茶客1")
        with self.rejected():
            self.act(0, "disband", room)
        with self.rejected():
            self.act(1, "kick", old, seat=2)
        room = self.act(1, "kick", room, seat=2)
        self.assertIsNone(self.post(2, "state")["room"])
        with self.rejected():
            self.post(2, "join", code=key)
        self.act(1, "leave", room)
        room = self.post(0, "state")["room"]
        self.assertEqual(room["host_seat"], 0)
        self.assertEqual(self.rooms()[0]["host"], "茶客0")
        self.act(0, "disband", room)
        self.assertFalse(self.rooms())

    def test_atomic_seats_and_ready(self):
        self.accounts(3)
        room = self.post(0, "create")["room"]
        for _ in range(2):
            room = self.act(0, "add_bot", room)

        def join(i):
            try:
                self.post(i, "quick")
                return i
            except HTTPError as error:
                error.close()
                return None

        with ThreadPoolExecutor(2) as pool:
            winners = list(filter(None, pool.map(join, [1, 2])))
        self.assertEqual(len(winners), 1)
        other = winners[0]
        room = self.post(0, "state")["room"]
        self.assertEqual(len(room["members"]), 4)
        with self.rejected():
            self.act(0, "start", room)
        room = self.act(other, "ready", room, ready=True)
        room = self.act(0, "settings", room, title="好友场")
        self.assertTrue(room["members"][3]["ready"])
        room = self.act(0, "settings", room, characters=True, bot_level=1)
        self.assertFalse(room["members"][3]["ready"])
        room = self.act(other, "ready", room, ready=True)
        with self.rejected():
            self.act(0, "start", room, characters=False)
        room = self.act(0, "start", room)
        self.assertEqual(room["game"]["stage"], "characters")
        self.assertEqual(room["game"]["bot_levels"], [1]*4)
        self.assertEqual(self.rooms()[0]["status"], "playing")
        for route in ("ready", "kick", "settings", "disband", "transfer", "remove_bot"):
            with self.rejected():
                self.act(0, route, room, seat=3)
        room = self.act(0, "end_match", room)
        self.assertFalse(room["members"][3]["ready"])

    def test_parallel_ready_and_poll_cache(self):
        self.accounts(4)
        r = self.post(0,"create")["room"]
        for i in (1,2,3):
            r = self.post(i,"join",code=r["code"])["room"]
        def ready(i):
            return self.act(i,"ready",r,ready=True)

        with ThreadPoolExecutor(3) as pool:
            list(pool.map(ready,(1,2,3)))
        with self.rejected():
            ready(1)
        before = self.post(0,"state")["room"]
        self.assertTrue(all(p["ready"] for p in before["members"]))
        r = self.act(0,"settings",before,characters=True)
        with self.rejected():
            self.act(2,"ready",before,ready=True)
        for i in (1,2,3):
            r = ready(i)
        game = self.act(0,"start",r)
        known = [r["code"], 0, game["rev"]]
        brief = self.post(0,"state",known_game=known)["room"]
        self.assertTrue(brief["same_game"])
        self.assertNotIn("game",brief)
        self.assertIn("game",self.post(1,"state",known_game=known)["room"])
        self.act(0,"move",game,action={"op":"character","value":1})
        self.assertIn("game",self.post(0,"state",known_game=known)["room"])

    def test_presence_and_old_room(self):
        self.accounts(2)
        self.assertEqual(self.post(0, "pulse")["online"], 2)
        old = self.api(0, "create")["room"]
        self.assertFalse(old["managed"])
        self.assertFalse(self.rooms())
        self.act(0, "leave", old)
        room = self.post(0, "create")["room"]
        self.api(0, "logout")
        self.assertEqual(self.post(1, "pulse")["online"], 1)
        self.assertFalse(self.rooms(1)[0]["online"])
        with self.rejected():
            self.post(1, "quick")
        self.tokens[0] = self.api(0, "login", name="茶客0", password="test-password")["token"]
        self.assertEqual(self.post(1, "quick")["room"]["code"], room["code"])


if __name__ == "__main__":
    unittest.main()
