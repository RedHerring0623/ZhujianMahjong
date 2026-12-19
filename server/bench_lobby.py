"""Concurrent loopback smoke run with disposable accounts, database and referee."""
from collections import defaultdict
from concurrent.futures import ThreadPoolExecutor
import json
import statistics
import threading
import time

from test_lobby import LobbyCase
from test_online import legal_move


def run():
    case = LobbyCase()
    case.setUp()
    try:
        case.accounts(24)
        r = case.post(0, "create")["room"]
        for _ in range(3):
            r = case.act(0, "add_bot", r)
        for user in range(1, 12):
            case.post(user, "create")
        r = case.act(0, "start", r)
        r = case.act(0, "move", r, action={"op":"pick", "value":r["game"]["offers"][0]})
        assert r["game"]["stage"] == "play"
        known = [r["code"], 0, r["rev"]]
        full = case.post(0, "state")
        brief = case.post(0, "state", known_game=known)
        assert brief["room"]["same_game"] and "game" not in brief["room"]
        print("state bytes:",*[len(json.dumps(v,ensure_ascii=False).encode()) for v in (full,brief)])
        print("24 test accounts / 12 workers / socket backlog", case.http.request_queue_size)
        barrier = threading.Barrier(12)

        def poll(index):
            samples = []
            barrier.wait(timeout=20)
            for i in range(36):
                n = index + 12*(i%2) if index else 0
                route, payload = ("state",{})
                if index==0:
                    payload = {"known_game":known}
                elif (i+index)%17==0:
                    route = "pulse"
                elif (i+index)%3==1:
                    route, payload = "feed",{"channel":"world"}
                elif (i+index)%3==2:
                    route = "lobby"
                if i==27 and index>0:
                    route, payload = "send",{"channel":"world","text":f"欢迎{n}","nonce":f"smoke-{n}"}
                t = time.perf_counter()
                x = case.post(n, route, **payload)
                samples.append((route, (time.perf_counter()-t)*1000))
                if index==0:
                    assert x["room"].get("same_game")
                    if i in (7,17,27):
                        room = case.post(0, "state")["room"]
                        if room["game"]["stage"]=="play":
                            action = legal_move(room["game"])
                            assert action, "bot stalled"
                            t = time.perf_counter()
                            room = case.act(0,"move",room,action=action)
                            samples.append(("move", (time.perf_counter()-t)*1000))
                            known[2] = room["rev"]
                time.sleep(0.025)
            return samples
        byroute = defaultdict(list)
        with ThreadPoolExecutor(12) as pool:
            for group in pool.map(poll, range(12)):
                for route, ms in group:
                    byroute[route].append(ms)
        for route, samples in sorted(byroute.items()):
            print(f"{route:>6} {len(samples):3d} p50 {statistics.median(samples):5.1f} p95 {sorted(samples)[int(len(samples)*.95)]:5.1f} max {max(samples):5.1f} ms")
        assert len(case.post(0,"feed",channel="world")["messages"])==11
    finally:
        case.doCleanups()


if __name__ == "__main__":
    run()
