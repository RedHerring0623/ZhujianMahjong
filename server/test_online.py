"""Run with GODOT set to the console/headless executable. Uses an isolated database."""
import base64
import json
import os
from contextlib import contextmanager
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import threading
import unittest
from unittest.mock import patch
from urllib.error import HTTPError
from urllib.parse import urlencode
from urllib.request import Request, urlopen

import app
import service


class QuietHandler(app.Handler):
    def log_message(self, *args):
        pass


class ServiceCase(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        original = service.DATA
        self.addCleanup(setattr,service,"DATA",original)
        service.DATA = Path(temp.name)
        mods = patch.dict(os.environ, MAHJONG_MODS=str(service.DATA / "mods"))
        mods.start()
        self.addCleanup(mods.stop)
        self.http = app.ThreadingHTTPServer(("127.0.0.1",0),QuietHandler)
        self.http.password = service.initialize()
        self.http.csrf = "test-csrf"
        self.url = f"http://127.0.0.1:{self.http.server_port}"
        self.tokens = {}
        threading.Thread(target=self.http.serve_forever,daemon=True).start()
        self.addCleanup(self.http.server_close)
        self.addCleanup(self.http.shutdown)
        self.addCleanup(service.engine.close)

    def api(self, account, path, **data):
        headers = {"Content-Type":"application/json","Authorization":"Bearer "+self.tokens.get(account,"")}
        req = Request(self.url+"/api/"+path,data=json.dumps(data).encode(),headers=headers)
        with urlopen(req,timeout=75) as result:
            return json.load(result)

    @contextmanager
    def rejected(self):
        with self.assertRaises(HTTPError) as caught:
            yield
        caught.exception.close()


class OnlineMatch(ServiceCase):
    @unittest.skipUnless(sys.platform == "win32", "Windows Credential Manager")
    def test_remember_login(self):
        with service.database(True) as db:
            invite = service.issue_invite(db)
        project = Path(__file__).resolve().parents[1] / "client"
        cmd = [os.getenv("GODOT","godot"), "--headless", "--path", str(project),
               "--script", "res://tests/remember_login_test.gd", "--", self.url]
        try:
            for step in ["register", "reopen", "forgotten"]:
                subprocess.run([*cmd, step, invite, str(service.DATA/"client-server.cfg")], check=True, timeout=30)
        finally:
            subprocess.run([*cmd, "cleanup"], check=True, timeout=15)

    def test_full_match(self):
        with self.rejected():
            urlopen(self.url+"/admin")
        auth = base64.b64encode(("admin:"+self.http.password).encode()).decode()
        for i in range(5):
            req = Request(self.url+"/admin/invite",data=urlencode({"csrf":self.http.csrf}).encode(),
                          headers={"Authorization":"Basic "+auth})
            with urlopen(req) as resp:
                code = re.search(r"<td>([0-9A-F]{16})</td>",resp.read().decode())[1]
            self.tokens[i] = self.api(i,"register",name=f"玩家{i}",password="test-password",invite=code)["token"]
            with self.rejected():
                self.api(i,"register",name="重复注册",password="test-password",invite=code)
        room = self.api(0,"create")["room"]
        key = room["code"]
        with self.rejected():
            self.api(0,"start",code=key,rev=room["rev"])
        self.api(0,"friend",name="玩家1")
        self.api(1,"friend",name="玩家0")
        self.api(0,"challenge",code=key,name="玩家1")
        self.assertEqual(self.api(1,"state")["challenges"][0]["code"],key)
        for i in (1,2,3):
            room = self.api(i,"join",code=key)["room"]
        with self.rejected():
            self.api(4,"join",code=key)
        with self.rejected():
            self.api(3,"start",code=key,rev=room["rev"])
        room = self.api(0,"start",code=key,rev=room["rev"])["room"]
        initial_rev = room["rev"]
        catalog = Path(__file__).resolve().parents[1] / "client/game/augments/catalog.json"
        tiers = {card["id"]:card["tier"] for card in json.loads(catalog.read_text(encoding="utf-8"))}
        selected = [[] for _ in range(4)]
        for step in range(1200):
            views = [self.api(i,"state")["room"]["game"] for i in range(4)]
            if room["status"]=="finished":
                break
            action = None
            if room["game"]["stage"] == "draft":
                self.assertEqual(len({tiers[card] for view in views for card in view["offers"]}), 1)
            for i,g in enumerate(views):
                self.assertNotIn("hands",g)
                self.assertNotIn("state",g)
                if g["stage"]=="draft" and g["offers"]:
                    self.assertLessEqual(g["number"],3)
                    self.assertEqual(len(set(g["offers"])),3)
                    self.assertFalse(set(selected[i]).intersection(g["offers"]))
                    selected[i].append(g["offers"][0])
                    action = {"op":"pick","value":g["offers"][0]}
                elif g["stage"]=="between" and not g["confirmed"]:
                    action = {"op":"next","tiles":g["carry"][:5]}
                elif g["stage"]=="play":
                    self.assertEqual(g["cards"], selected[i])
                    self.assertEqual(len(g["cards"]), min(g["number"],3))
                    action = legal_move(g)
                if action is not None:
                    break
            self.assertIsNotNone(action)
            previous = initial_rev if step < 4 else room["rev"]
            room = self.api(i,"move",rev=previous,code=key,action=action)["room"]
            if step == 0 or room["status"]=="finished":
                with self.rejected():
                    self.api(i,"move",rev=previous,code=key,action=action)
            if step == 8:
                service.engine.close()
                self.tokens[i] = self.api(i,"login",name=f"玩家{i}",password="test-password")["token"]
                self.assertEqual(self.api(i,"state")["room"],room)
        else:
            self.fail("match did not finish")
        self.assertEqual(len(views[0]["history"]),5)
        for i in range(4):
            state = self.api(i,"state")
            points = sum(hand["delta"][i] for hand in views[i]["history"])
            self.assertEqual(points,state["user"]["points"])
            self.assertEqual(points,views[i]["scores"][i])
        for i in (0, 1):
            ballot = self.api(i,"rematch",code=key,rev=room["rev"])["room"]
            self.assertEqual(ballot["status"], "finished")
            self.assertTrue(ballot["members"][i]["again"])
        for i in (2, 3):
            self.assertIsNone(self.api(i,"leave",code=key)["room"])
        record = self.api(0,"history")
        self.assertEqual(len(record["games"]),1)
        self.assertEqual(record["games"][0]["delta"],views[0]["scores"][0])
        self.assertEqual(len(record["recent"]),3)
        self.assertEqual(set(record["games"][0]["hands"][0]), {"winner","delta"})
        kept = self.api(0,"state")["room"]
        self.assertEqual((kept["status"],kept["code"],len(kept["members"])),("waiting",key,2))
        self.assertNotIn("game", kept)
        with self.rejected():
            self.api(1,"rematch",code=key,rev=room["rev"])
        for i in (0,1):
            self.assertEqual(self.api(i,"state")["user"]["points"],views[i]["scores"][i])
            self.assertIsNone(self.api(i,"leave",code=key)["room"])
        self.assertEqual(sum(views[0]["scores"]),0)
        print(f"Four accounts, five hands, {step} actions, scores {views[0]['scores']}")

    def test_host_ends_match(self):
        for i in range(3):
            with service.database(True) as db:
                invite = service.issue_invite(db)
            self.tokens[i] = self.api(i,"register",name=f"房主测试{i}",password="test-password",invite=invite)["token"]
        key = self.api(0,"create")["room"]["code"]
        self.api(1,"join",code=key)
        self.api(0,"leave",code=key)
        room = self.api(2,"join",code=key)["room"]
        self.assertEqual(room["host_seat"],1)
        for _ in range(2):
            room = self.api(1,"add_bot",code=key,rev=room["rev"])["room"]
        room = self.api(1,"start",code=key,rev=room["rev"])["room"]
        self.assertTrue(room["can_end_match"])
        self.assertFalse(self.api(2,"state")["room"]["can_end_match"])
        with self.rejected():
            self.api(2,"end_match",code=key,rev=room["rev"])
        other_seat = self.api(2,"state")["room"]["seat"]
        for _ in range(500):
            if room["game"]["stage"] == "between":
                break
            for account in [1,2]:
                g = self.api(account,"state")["room"]["game"]
                if g["stage"] == "draft":
                    action = {"op":"pick","value":g["offers"][0]} if g["offers"] else None
                else:
                    action = legal_move(g)
                if action:
                    room = self.api(account,"move",code=key,rev=room["rev"],action=action)["room"]
                    break
            else:
                self.fail("neither player has an action")
        self.assertEqual(room["game"]["stage"],"between")
        delta = room["game"]["history"][0]["delta"]
        rev = room["rev"]
        ended = self.api(1,"end_match",code=key,rev=rev)
        self.assertEqual(ended["user"]["points"],delta[1])
        self.assertEqual(ended["room"]["status"],"waiting")
        self.assertNotIn("game",ended["room"])
        self.assertEqual(self.api(2,"state")["user"]["points"],delta[other_seat])
        with self.rejected():
            self.api(1,"end_match",code=key,rev=rev)
        again = self.api(1,"start",code=key,rev=ended["room"]["rev"])["room"]
        self.assertEqual(again["game"]["stage"],"draft")
        ended = self.api(1,"end_match",code=key,rev=again["rev"])
        self.assertEqual(ended["user"]["points"],delta[1])

    def test_expansion_room(self):
        project = Path(__file__).resolve().parents[1]
        catalog = project / "client/game/augments/catalog.json"
        official = {card["id"] for card in json.loads(catalog.read_text(encoding="utf-8"))}
        os.environ["MAHJONG_MODS"] = str(project / "modding/examples")
        manifest = service.engine.run({"catalog":True})
        self.assertFalse(manifest["errors"])
        self.assertIn("bamboo_school", manifest["packs"])
        signature = manifest["signature"]
        self.assertEqual(len(signature), 64)
        for i in range(2):
            with service.database(True) as db:
                invite = service.issue_invite(db)
            self.tokens[i] = self.api(i,"register",name=f"扩展测试{i}",password="test-password",invite=invite)["token"]
        with self.rejected():
            self.api(0, "create", modded=True, modset="wrong")
        room = self.api(0, "create", modded=True, modset=signature)["room"]
        code = room["code"]
        with self.rejected():
            self.api(1, "join", code=code)
        self.api(1, "join", code=code, modset=signature)
        self.api(1, "leave", code=code)
        room = self.api(0,"state",modset=signature)["room"]
        for _ in range(3):
            room = self.api(0,"add_bot",code=code,rev=room["rev"],modset=signature)["room"]

        def send(route, **kwargs):
            return self.api(0,route,code=code,rev=room["rev"],modset=signature,**kwargs)["room"]

        # Get a real draft with a player expansion in the first hand.
        for _ in range(80):
            room = send("start")
            choices = [c for c in room["game"]["offers"] if c not in official]
            if choices:
                break
            room = send("end_match")
        self.assertTrue(choices)
        wrong = self.api(0,"state",modset="different")["room"]
        self.assertTrue(wrong["incompatible"])
        self.assertNotIn("game",wrong)
        with self.rejected():
            self.api(0,"move",code=code,rev=room["rev"],modset="different",action={"op":"pick","value":choices[0]})
        with self.rejected():
            send("move",action={"op":"pick","value":1000001})
        recorded = [room]
        room = send("move",action={"op":"pick","value":choices[0]})
        self.assertIn(choices[0],room["game"]["cards"])
        recorded.append(room)
        service.engine.close()
        self.assertEqual(self.api(0,"state",modset=signature)["room"],room)
        own_discards = False
        bot_draw = False
        drew_again = False
        for step in range(600):
            g = room["game"]
            if g["stage"] == "finished":
                break
            if g["stage"] == "draft":
                action = {"op":"pick","value":g["offers"][0]}
            elif g["stage"] == "between":
                action = {"op":"next"}
            else:
                action = legal_move(g)
            self.assertIsNotNone(action)
            room = send("move",action=action)
            if room["game"]["stage"]=="play" and not drew_again:
                recorded.append(room)
                for event in room["game"]["events"]:
                    if event["rev"] != room["rev"]:
                        continue
                    if event["kind"]=="augment" and event["owner"] != 0:
                        self.assertFalse(event["before"] or event["after"])
                    if event["kind"]=="discard" and event["owner"]==0:
                        own_discards = True
                    if event["kind"]=="draw" and own_discards:
                        if event["owner"] != 0:
                            bot_draw = True
                        elif bot_draw:
                            drew_again = True
        self.assertTrue(drew_again)
        self.assertEqual(g["stage"],"finished")
        self.assertEqual(len(g["history"]),5)
        self.assertEqual(self.api(0,"state",modset=signature)["user"]["points"],0)
        capture = service.DATA / "mod-responses.json"
        capture.write_text(json.dumps(recorded,ensure_ascii=False),encoding="utf-8")
        replay = subprocess.run([os.environ.get("GODOT","godot"),"--headless","--path",str(project/"client"),
                                 "--script",str(project/"server/test_mod_ui.gd"),"--",str(capture)],
                                stdout=subprocess.PIPE,stderr=subprocess.STDOUT,encoding="utf-8",errors="replace",
                                check=True,timeout=45)
        self.assertNotIn("ERROR:",replay.stdout)
        self.assertIn("HTTP mod room playback: 0 failures.",replay.stdout)
        self.api(0,"leave",code=code)
        ordinary = self.api(0,"create",modset=signature)["room"]
        self.assertNotIn("modset",ordinary)
        referee = service.engine.run({"names":["东","南","西","北"]})
        for view in referee["views"]:
            self.assertEqual(len(view["offers"]), 3)
            self.assertTrue(set(view["offers"]) <= official)

    def test_expansion_resume_and_early_end(self):
        os.environ["MAHJONG_MODS"] = str(Path(__file__).resolve().parents[1]/"modding/examples")
        signature = service.engine.run({"catalog":True})["signature"]
        with service.database(True) as db:
            invite = service.issue_invite(db)
        self.tokens[0] = self.api(0,"register",name="扩展房主",password="test-password",invite=invite)["token"]
        room = self.api(0,"create",modded=True,modset=signature)["room"]
        code = room["code"]

        def send(route, **kwargs):
            return self.api(0,route,code=code,rev=room["rev"],modset=signature,**kwargs)["room"]

        for _ in range(3):
            room = send("add_bot")
        room = send("start")
        service.engine.close()
        with patch.dict(os.environ, MAHJONG_MODS=str(service.DATA/"empty")):
            with self.rejected():
                send("move",action={"op":"pick","value":room["game"]["offers"][0]})
            self.assertEqual(self.api(0,"state",modset=signature)["room"],room)
        service.engine.close()
        room = send("move",action={"op":"pick","value":room["game"]["offers"][0]})
        for _ in range(300):
            if room["game"]["stage"]=="between":
                break
            room = send("move",action=legal_move(room["game"]))
        self.assertEqual(room["game"]["stage"],"between")
        room = send("end_match")
        self.assertEqual(room["status"],"waiting")
        self.assertEqual(self.api(0,"state",modset=signature)["user"]["points"],0)

    def test_previous_rooms_migrate_as_official(self):
        with service.database(True) as db:
            db.execute("ALTER TABLE rooms DROP COLUMN modset")
            db.execute("INSERT INTO rooms(code,status,rev,state) VALUES('123456','playing',7,'old')")
        service.initialize()
        service.initialize()
        with service.database() as db:
            row = db.execute("SELECT modset,rev,state FROM rooms WHERE code='123456'").fetchone()
        self.assertEqual(tuple(row),("",7,"old"))

    def test_character_selection(self):
        for seat in range(2):
            with service.database(True) as db:
                invite = service.issue_invite(db)
            self.tokens[seat] = self.api(seat,"register",name=f"选角{seat}",password="test-password",invite=invite)["token"]
        room = self.api(0,"create")["room"]
        key = room["code"]
        room = self.api(1,"join",code=key)["room"]
        for _ in range(2):
            room = self.api(0,"add_bot",code=key,rev=room["rev"])["room"]
        with self.rejected():
            self.api(1,"start",code=key,rev=room["rev"],characters=True)
        with self.rejected():
            self.api(0,"start",code=key,rev=room["rev"],characters="yes")
        for level in [-1, 2, "1", True, 0.5, None]:
            with self.rejected():
                self.api(0,"start",code=key,rev=room["rev"],bot_level=level)
        with self.rejected():
            self.api(1,"start",code=key,rev=room["rev"],bot_level=1)
        result = self.api(0,"start",code=key,rev=room["rev"],characters=True,bot_level=1)
        self.assertEqual(result["bot_level_api"],1)
        self.assertEqual(result["room"]["game"]["bot_levels"],[1]*4)
        self.assertEqual(result["character_api"],1)
        first = result["room"]["rev"]
        self.assertEqual(result["room"]["game"]["stage"],"characters")
        with self.rejected():
            self.api(0,"move",code=key,rev=first,action={"op":"character","value":0})
        command = {"op":"character","value":4}
        room = self.api(0,"move",code=key,rev=first,action=command)["room"]
        self.assertEqual(room["game"]["character"],4)
        service.engine.close()
        waiting = self.api(1,"state")["room"]["game"]
        self.assertEqual(waiting["bot_levels"],[1]*4)
        self.assertEqual((waiting["character"],waiting["ready"],waiting["events"]),(0,1,[]))
        self.assertNotIn("characters",waiting)
        with self.rejected():
            self.api(0,"move",code=key,rev=first,action=command)
        # Independent choices can legitimately refer to the same revision.
        room = self.api(1,"move",code=key,rev=first,action=command)["room"]
        self.assertEqual(room["game"]["characters"][:2],[4,4])
        self.assertEqual(room["game"]["stage"],"draft")
        self.assertEqual(room["game"]["ready"],2)
        self.assertEqual(self.api(0,"state")["room"]["game"]["characters"],room["game"]["characters"])
        with self.rejected():
            self.api(1,"end_match",code=key,rev=room["rev"])
        room = self.api(0,"end_match",code=key,rev=room["rev"])["room"]
        self.assertNotIn("game",room)
        self.assertEqual(self.api(1,"state")["user"]["points"],0)
        room = self.api(0,"start",code=key,rev=room["rev"])["room"]
        self.assertEqual(room["game"]["stage"],"draft")
        self.assertNotIn("characters",room["game"])
        self.assertEqual(room["game"]["bot_levels"],[0]*4)

    def test_character_game(self):
        with service.database(True) as db:
            invite = service.issue_invite(db)
        self.tokens[0] = self.api(0,"register",name="试技",password="test-password",invite=invite)["token"]
        room = self.api(0,"create")["room"]
        key = room["code"]
        for _ in range(3):
            room = self.api(0,"add_bot",code=key,rev=room["rev"])["room"]
        room = self.api(0,"start",code=key,rev=room["rev"],characters=True,bot_level=1)["room"]
        room = self.api(0,"move",code=key,rev=room["rev"],action={"op":"character","value":5})["room"]
        roster = room["game"]["characters"]
        self.assertEqual(roster[0],5)
        self.assertEqual(len(set(roster)),4)
        self.assertTrue(set(roster) <= set(range(1,6)))
        used = set()
        for _ in range(600):
            game = room["game"]
            self.assertEqual(game["characters"],roster)
            self.assertEqual(game["bot_levels"],[1]*4)
            for event in game["events"]:
                frame = event["board"]
                for other in frame["techniques"][1:]:
                    self.assertNotIn("truth",other)
                if event["kind"]=="technique" and event["owner"]!=0:
                    self.assertEqual((event["before"],event["after"]),([],[]))
            if game["stage"]=="finished":
                break
            if game["stage"]=="draft":
                action = {"op":"pick","value":game["offers"][0]}
            elif game["stage"]=="between":
                action = {"op":"next"}
            elif game.get("technique",{}).get("groups"):
                self.assertNotIn(game["number"],used)
                used.add(game["number"])
                choice = game["technique"]["groups"][0]
                face,extra = choice["choices"][0]
                action = {"op":"technique","tiles":choice["tiles"],"value":face,"extra":extra}
            else:
                action = legal_move(game)
            rev = room["rev"]
            room = self.api(0,"move",code=key,rev=rev,action=action)["room"]
            if action["op"]=="technique":
                with self.rejected():
                    self.api(0,"move",code=key,rev=rev,action=action)
                service.engine.close()
                self.assertEqual(self.api(0,"state")["room"],room)
        self.assertTrue(used)
        self.assertEqual(game["stage"],"finished")
        self.assertEqual(len(game["history"]),5)
        self.assertTrue(all(h["characters"]==roster for h in game["history"]))
        self.assertEqual(self.api(0,"state")["user"]["points"],game["scores"][0])

    def test_bot_room(self):
        for i in range(2):
            with service.database(True) as db:
                invite = service.issue_invite(db)
            self.tokens[i] = self.api(i,"register",name=f"玩家{i}",password="test-password",invite=invite)["token"]
        room = self.api(0,"create")["room"]
        key = room["code"]
        room = self.api(0,"add_bot",code=key,rev=room["rev"])["room"]
        room = self.api(1,"join",code=key)["room"]
        with self.rejected():
            self.api(1,"add_bot",code=key,rev=room["rev"])
        self.api(0,"leave",code=key)
        room = self.api(1,"state")["room"]
        self.assertEqual(room["host_seat"],room["seat"])
        self.api(1,"leave",code=key)
        with self.rejected():
            self.api(0,"join",code=key)

        room = self.api(0,"create")["room"]
        key = room["code"]
        for _ in range(3):
            room = self.api(0,"add_bot",code=key,rev=room["rev"])["room"]
        self.assertEqual(sum(p["is_bot"] for p in room["members"]),3)
        with self.rejected():
            self.api(0,"add_bot",code=key,rev=room["rev"])
        room = self.api(0,"start",code=key,rev=room["rev"])["room"]
        checked_legacy_picks = False
        catalog = Path(__file__).resolve().parents[1] / "client/game/augments/catalog.json"
        tiers = {card["id"]:card["tier"] for card in json.loads(catalog.read_text(encoding="utf-8"))}
        drafts = []
        for step in range(500):
            g = room["game"]
            if g["stage"] == "finished":
                break
            if g["stage"] == "draft":
                self.assertEqual(g["ready"],3)
                self.assertEqual(g["rerolls"],[True, True, True])
                self.assertFalse({"reserve","seen","plan","spent","draft_data"}.intersection(g))
                previous = g["offers"].copy()
                seen = set(previous)
                rank = tiers[previous[0]]
                drafts.append(rank)
                for slot in (2,0,1):
                    revision = room["rev"]
                    command = {"op":"reroll","value":slot}
                    room = self.api(0,"move",code=key,rev=revision,action=command)["room"]
                    g = room["game"]
                    self.assertNotIn(g["offers"][slot], seen)
                    self.assertEqual({tiers[c] for c in g["offers"]},{rank})
                    self.assertEqual(g["rerolls"][slot], slot in g.get("extra_slots", []))
                    self.assertEqual(g["ready"],3)
                    seen.add(g["offers"][slot])
                    previous[slot] = g["offers"][slot]
                    self.assertEqual(previous,g["offers"])
                    with self.rejected():
                        self.api(0,"move",code=key,rev=revision,action=command)
                    if slot in g.get("extra_slots", []):
                        room = self.api(0,"move",code=key,rev=room["rev"],action=command)["room"]
                        g = room["game"]
                        self.assertFalse(g["rerolls"][slot])
                        self.assertNotIn(g["offers"][slot], seen)
                        previous[slot] = g["offers"][slot]
                        seen.add(previous[slot])
                    with self.rejected():
                        self.api(0,"move",code=key,rev=room["rev"],action=command)
                service.engine.close()
                self.assertEqual(self.api(0,"state")["room"]["game"],g)
                action = {"op":"pick","value":g["offers"][0]}
            elif g["stage"] == "between":
                self.assertEqual(g["ready"],3)
                if g.get("trade"):
                    trade = g["trade"]
                    action = {"op":"replace" if trade["target"] else "redraft","value":trade["choices"][0]}
                else:
                    action = {"op":"next"}
            else:
                if not checked_legacy_picks:
                    with service.database(True) as db:
                        views = json.loads(db.execute("SELECT views FROM rooms WHERE code=?", (key,)).fetchone()[0])
                        for view in views:
                            view.pop("seat_cards")
                        db.execute("UPDATE rooms SET views=? WHERE code=?", (json.dumps(views), key))
                    restored = self.api(0,"state")["room"]["game"]
                    self.assertEqual(restored["seat_cards"], [v["cards"] for v in views])
                    self.assertTrue(all(restored["seat_cards"]))
                    checked_legacy_picks = True
                if g.get("listen_discards"):
                    action = {"op":"listen","tiles":g["listen_discards"][0]}
                elif g.get("withdraw") and not g["win"]:
                    action = {"op":"continue_listen"}
                elif g.get("listening") and g["phase"] == 0 and g["turn"] == g["seat"]:
                    self.assertTrue(g["win"], "automatic discard stopped without a self win")
                    action = {"op":"skip_win"} if step % 2 else {"op":"win"}
                else:
                    action = legal_move(g)
            self.assertIsNotNone(action, "room is waiting on a bot")
            if step == 5:
                service.engine.close()
            room = self.api(0,"move",code=key,rev=room["rev"],action=action)["room"]
        else:
            self.fail("bot match did not finish")
        self.assertEqual(len(g["history"]),5)
        self.assertEqual(len(drafts),3)
        self.assertEqual(self.api(0,"state")["user"]["points"],g["scores"][0])


def legal_move(g):
    if g["claims"]:
        return {"op":"claim","value":0}
    if g["actor"]!=g["seat"]:
        return None
    if g.get("suits"):
        return {"op":"choose_suit","value":g["suits"][0]}
    if g.get("pledge"):
        return {"op":"pledge","value":1,"card":g["effect_card"]}
    if g.get("prepare"):
        return {"op":"skip_prepare"}
    if g.get("tail"):
        return {"op":"supplement","value":0}
    if g["phase"]==0:
        if g["win"]:
            return {"op":"win"}
        if g.get("withdraw"):
            return {"op":"continue_listen"}
        if g["kongs"]:
            return {"op":"kong","value":0}
        hand = g["hand"]
        playable = hand.copy()
        if not g["meld_discard"]:
            for face in g["locks"]:
                playable.remove(face)
        def utility(f):
            return 99*(f==g["wildcard"])+3*hand.count(f)+sum(
                1 for other in hand if f<27 and f//9==other//9 and 0<abs(f-other)<=2)
        if g["pair"]:
            return {"op":"discard_pair","tiles":sorted(playable,key=utility)[:2]}
        return {"op":"discard","value":min(playable,key=utility)}
    if g["preview"]:
        return {"op":"stargaze","tiles":list(reversed(range(len(g["preview"]))))}
    if g["phase"]==3:
        return {"op":"reforge","tiles":g["hand"][:min(2, g.get("reforge_limit", 7))]}
    if g["phase"]==4:
        return {"op":"swap","value":0} if g["needs_draw"] else {"op":"finish_exchange"}
    if g["phase"]==6:
        return {"op":"convert","value":g["hand"][0]}
    return None


if __name__ == "__main__":
    unittest.main()
