"""Run the Godot frontend against disposable authenticated HTTP rooms and social routes."""
import json
import os
from pathlib import Path
import subprocess
import unittest
import service
from test_lobby import LobbyCase
from test_online import QuietHandler


class DropConnection(QuietHandler):
    def do_POST(self):
        if self.path.startswith("/offline/"):
            self.close_connection = True
            return
        super().do_POST()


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
        self.run_clients("lobby",0,1)
        self.assertIsNone(self.post(0,"state")["room"])
        dm = self.post(1,"feed",channel="private",name="茶客0")
        self.assertEqual(dm["messages"][-1]["text"],"等会儿一起玩！")

    def test_claim_while_chatting(self):
        self.accounts(2)
        room = self.post(0,"create")["room"]
        room = self.post(1,"join",code=room["code"])["room"]
        for _ in range(2):
            room = self.act(0,"add_bot",room)
        room = self.act(1,"ready",room,ready=True)
        room = self.act(0,"start",room)
        root = Path(__file__).resolve().parents[1]
        output = service.DATA/"before-claim.json"
        subprocess.run([os.environ.get("GODOT","godot"),"--headless","--path",str(root/"client"),
                        "--script",str(root/"server/test_claim.gd"),"--",str(output),"--before"],check=True,timeout=30)
        fixture = json.loads(output.read_text(encoding="utf8"))
        with service.database(True) as db:
            db.execute("UPDATE rooms SET state=?,views=?,rev=rev+1 WHERE code=?",
                       (fixture["state"],json.dumps(fixture["views"]),room["code"]))
        self.http.RequestHandlerClass = DropConnection
        self.run_clients("claim",1,0)
        current = self.post(1,"state")["room"]
        self.assertEqual(current["game"]["actor"],1)
        self.assertFalse(current["game"]["claims"])

    def run_clients(self, case, guest, host):
        project = Path(__file__).resolve().parents[1] / "client"
        env = dict(os.environ, TEST_ACCOUNT=self.tokens[guest], TEST_HOST=self.tokens[host])
        result = subprocess.run([os.environ.get("GODOT","godot"), "--headless", "--path", str(project),
                                 "--script","res://tests/teahouse_live_test.gd","--",self.url,case],
                                stdout=subprocess.PIPE,stderr=subprocess.STDOUT,
                                encoding="utf-8",errors="replace",timeout=60,env=env)
        self.assertEqual(result.returncode, 0, result.stdout)
        self.assertNotIn("ERROR:",result.stdout)
        self.assertIn("Live teahouse: 0 failures",result.stdout)


if __name__ == "__main__":
    unittest.main()
