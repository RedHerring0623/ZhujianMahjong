"""Disconnect handling through the HTTP API, with an isolated clock per seat."""
import json
import os
from pathlib import Path
import subprocess
import time
import unittest
from concurrent.futures import ThreadPoolExecutor

import lobby
import service
from test_lobby import LobbyCase
from test_online import legal_move


class Disconnect(LobbyCase):
    def setUp(self):
        super().setUp()
        self.accounts(3)

    def pair(self, **options):
        r = self.post(0,"create",**options)["room"]
        self.code = r["code"]
        r = self.post(1,"join",code=self.code)["room"]
        for _ in range(2):
            r = self.act(0,"add_bot",r)
        return self.act(1,"ready",r,ready=True)

    def age(self, seat, seconds=lobby.TAKEOVER_AFTER+5):
        with service.database(True) as db:
            past = int(time.time())-seconds
            uid = db.execute("SELECT uid FROM seats WHERE code=? AND seat=?", (self.code,seat)).fetchone()[0]
            db.execute("UPDATE seats SET active_at=? WHERE code=? AND seat=?", (past,self.code,seat))
            db.execute("UPDATE sessions SET seen=? WHERE uid=?", (past,uid))

    def state(self, who=0):
        return self.post(who,"state")["room"]

    def test_default_keeps_seats(self):
        r = self.pair()
        self.assertFalse(r["auto_play"])
        with self.rejected():
            self.act(1,"settings",r,auto_play=True)
        with self.rejected():
            self.act(0,"settings",r,auto_play=1)
        r = self.act(0,"start",r)
        self.age(1)
        self.post(0,"pulse",resume_bots=True,bots=[1])
        self.assertEqual(self.state()["rev"],r["rev"])
        self.assertFalse(self.state()["members"][1]["delegated"])
        with self.rejected():
            self.post(0,"resume_bots",code=self.code)
        with self.rejected():
            self.act(0,"move",r,action={"op":"resume_bots","resume_bots":True,"bots":[1]})
        self.assertTrue(self.state(1)["game"]["offers"])

    def test_grace_and_reconnect(self):
        old = self.pair()
        r = self.act(0,"settings",old,auto_play=True)
        self.assertFalse(r["members"][1]["ready"])
        self.assertTrue(self.rooms(2)[0]["auto_play"])
        with self.rejected():
            self.act(1,"ready",old,ready=True)
        r = self.act(1,"ready",r,ready=True)
        r = self.act(0,"start",r)
        self.age(1,60)
        self.post(0,"pulse")
        self.assertEqual(r["rev"],self.state()["rev"])
        self.age(1)
        self.age(0)
        self.post(2,"pulse")
        self.assertEqual(r["rev"],self.state()["rev"])
        service.initialize()
        self.post(0,"pulse")
        self.assertEqual(r["rev"],self.state()["rev"])
        self.age(1)
        self.post(1,"pulse")
        p = self.state(1)
        self.assertFalse(p["members"][1]["delegated"])
        self.assertEqual(p["rev"],r["rev"])
        r = self.act(1,"move",p,action={"op":"pick","value":p["game"]["offers"][0]})
        self.assertFalse(r["game"]["offers"])

    def test_roles_and_resumed_ownership(self):
        r = self.pair(auto_play=True,characters=True,allow_watch=True)
        r = self.act(0,"start",r)
        r = self.act(0,"move",r,action={"op":"character","value":1})
        self.age(1)
        with ThreadPoolExecutor(3) as pool:
            list(pool.map(lambda _: self.post(0,"pulse"), range(3)))
        after = self.state()
        self.assertEqual(after["rev"],r["rev"]+1)
        self.assertEqual(after["game"]["stage"],"draft")
        self.assertTrue(after["members"][1]["delegated"])
        self.assertTrue(after["game"]["offers"])
        self.assertFalse(self.state(1)["game"]["offers"])
        public = self.post(2,"watch",code=self.code)
        self.assertEqual(public["rev"],after["rev"])
        self.assertNotIn("offers",public["table"])
        self.tokens[1] = self.api(1,"login",name="茶客1",password="test-password")["token"]
        self.assertFalse(self.state(1)["members"][1]["delegated"])
        self.assertTrue(self.state(1)["members"][1]["online"])
        self.act(0,"end_match",after)

    def test_stalled_claim(self):
        self.act(0,"start",self.pair(auto_play=True))
        root = Path(__file__).resolve().parents[1]
        output = service.DATA/"claim.json"
        subprocess.run([os.getenv("GODOT","godot"),"--headless","--path",str(root/"client"),
                        "--script",str(root/"server/test_claim.gd"),"--",str(output)],check=True,timeout=30)
        fixture = json.loads(output.read_text(encoding="utf8"))
        with service.database(True) as db:
            db.execute("UPDATE rooms SET state=?,views=?,rev=rev+1 WHERE code=?",
                       (fixture["state"],json.dumps(fixture["views"]),self.code))
        before = self.state(1)
        self.assertTrue(before["game"]["claims"])
        self.age(1)
        self.post(0,"pulse")
        after = self.state()
        self.assertEqual(after["rev"],before["rev"]+1)
        self.assertFalse(self.state(1)["game"].get("claims"))
        self.assertTrue(after["game"]["events"])
        self.post(1,"pulse")
        self.assertFalse(self.state(1)["members"][1]["delegated"])
        with self.rejected():
            self.act(1,"move",before,action={"op":"claim","value":0})

    def test_five_hands_with_a_disconnected_human(self):
        r = self.act(0,"start",self.pair(auto_play=True))
        self.age(1)
        self.post(0,"pulse")
        r = self.state()
        self.assertTrue(r["members"][1]["delegated"])
        for _ in range(480):
            game = r["game"]
            if game["stage"] == "finished":
                break
            if game["stage"] == "draft":
                action = {"op":"pick","value":game["offers"][0]}
            elif game["stage"] == "between":
                action = {"op":"next","tiles":game["carry"][:5]}
            else:
                action = legal_move(game)
                self.assertIsNotNone(action)
            previous = r
            r = self.act(0,"move",r,action=action)
        self.assertEqual(r["status"],"finished")
        self.assertEqual(len(r["game"]["history"]),5)
        self.assertFalse(r["members"][1]["is_bot"])
        self.assertFalse(r["members"][1]["delegated"])
        self.post(0,"pulse")
        with self.rejected():
            self.act(0,"move",previous,action=action)
        for i in (0,1):
            net = sum(hand["delta"][i] for hand in r["game"]["history"])
            self.assertEqual(self.post(i,"state")["user"]["points"],net)
            self.assertEqual(len(self.post(i,"history")["games"]),1)


if __name__ == "__main__":
    unittest.main()
