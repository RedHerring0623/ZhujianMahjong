"""Run the Godot frontend against disposable authenticated HTTP rooms and social routes."""
import os
from pathlib import Path
import subprocess
import unittest
from test_lobby import LobbyCase


class LiveClient(LobbyCase):
    def test_tea_house(self):
        self.accounts(4)
        self.post(0, "friend", name="茶客1")
        self.post(1, "friend", name="茶客0")
        room = self.post(1, "create", title="风过竹林", room_password="7788")["room"]
        self.post(1, "challenge", name="茶客0", code=room["code"])
        self.post(2, "create", private=True, title="不列出的房间")
        self.post(3, "create", title="三缺一")
        self.post(3, "send", channel="world", text="来喝茶", nonce="public01")
        project = Path(__file__).resolve().parents[1] / "client"
        env = dict(os.environ, TEST_ACCOUNT=self.tokens[0], TEST_HOST=self.tokens[1])
        result = subprocess.run([os.environ.get("GODOT","godot"), "--headless", "--path", str(project),
                                 "--script","res://tests/teahouse_live_test.gd","--",self.url],
                                stdout=subprocess.PIPE,stderr=subprocess.STDOUT,
                                encoding="utf-8",errors="replace",timeout=60,env=env)
        self.assertEqual(result.returncode, 0, result.stdout)
        self.assertNotIn("ERROR:",result.stdout)
        self.assertIn("Live teahouse: 0 failures",result.stdout)
        self.assertIsNone(self.post(0,"state")["room"])
        dm = self.post(1,"feed",channel="private",name="茶客0")
        self.assertEqual(dm["messages"][-1]["text"],"等会儿一起玩！")


if __name__ == "__main__":
    unittest.main()
