"""Run reproducible paired Godot hands in independent chunks and report sampling error."""
import argparse
import concurrent.futures
import json
import math
import os
import random
from pathlib import Path
import shutil
import statistics
import subprocess

ROOT = Path(__file__).resolve().parents[2]
PROFILES = {"natural": (0, ""), "quick": (6, ""), "ascension": (8, ""),
            "dragons": (1, ""), "40-30-20-10": (20,"40,30,20,10"),
            "36-30-22-12": (20,"36,30,22,12"), "46-28-18-8": (20,"46,28,18,8"),
            "48-47-4-1": (20,"48,47,4,1"), "34-33-32-1": (20,"34,33,32,1")}
PROFILES["solo"] = (16, "")
PROFILES["heroic"] = (18, "")
PROFILES["oracle"] = (28, "")
for pace in [40, 60, 75, 85, 90, 95, 99, 100]:
    PROFILES[f"paced-{pace}"] = (20, "34,33,32,1")

def run_chunk(task):
    exe, profile, start, n, diagnostics, mixed = task
    card, weights = PROFILES[profile]
    args = [exe, "--headless", "--single-threaded-scene", "--path", str(ROOT/"client"),
            "-s", "res://tests/guided_sim.gd", "--", str(start), str(n), str(card)]
    args += [weights or "40,30,20,10", profile.split("-")[1] if profile.startswith("paced-") else "0"]
    if diagnostics:
        args.append("diagnostics")
    if mixed:
        args.append("mixed")
    p = subprocess.run(args, capture_output=True, encoding="utf-8", errors="replace",
                       creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
    if p.returncode or "ERROR:" in p.stderr:
        raise RuntimeError(p.stderr + p.stdout[:500])
    return profile, json.loads(next(line for line in p.stdout.splitlines() if line.startswith("{")))

def summarize(chunks):
    rows = [row for c in chunks for row in c["samples"]]
    totals = {k: sum(c[k] for c in chunks) for k in
              ["hands","wins","self","within","draws","net","fan","exhaustive"]}
    n, wins = totals["hands"], totals["wins"]
    totals["draws_per_win"] = round(totals["draws"]/wins, 4) if wins else None
    # Bootstrap blocks of consecutive seeds; a full block rotates all seats.
    blocks = [(sum(r[0] for r in rows[i:i+16]), sum(r[1] for r in rows[i:i+16]))
              for i in range(0,n,16)]
    rng = random.Random(20261203)
    replicas = []
    for _ in range(2000):
        sample = rng.choices(blocks, k=len(blocks))
        successes = sum(w for _,w in sample)
        if successes:
            replicas.append(sum(d for d,_ in sample)/successes)
    replicas.sort()
    totals["block_bootstrap95"] = ([round(replicas[int(q*(len(replicas)-1))],4) for q in (.025,.975)]
                                   if len(blocks)>1 and replicas else None)
    totals["mean_net"] = round(totals["net"]/n,4)
    totals["mean_fan"] = round(totals["fan"]/wins,4) if wins else None
    times = sorted(d for d,y,_ in rows if y)
    totals["median_win_draws"] = statistics.median(times) if wins else None
    totals["p90_win_draws"] = times[math.ceil(.9*wins)-1] if wins else None
    totals["pools"] = [sum(c["pools"][i] for c in chunks) for i in range(7)]
    totals["available_masks"] = [sum(c["masks"][i] for c in chunks) for i in range(16)]
    totals["paced_draws"] = sum(c["paced"] for c in chunks)
    for name in ("fans", "ready_times", "ready_to_self"):
        values = sorted(x for c in chunks for x in c[name])
        if values:
            totals[name] = {"count":len(values),"mean":round(statistics.mean(values),4),
                            "p50":statistics.median(values),"p90":values[math.ceil(.9*len(values))-1]}
    return totals

def main():
    parser = argparse.ArgumentParser()
    local = Path(os.getenv("LOCALAPPDATA","."))/"Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe"
    parser.add_argument("--godot", default=os.getenv("GODOT") or shutil.which("godot") or str(local))
    parser.add_argument("--hands", type=int, default=10000)
    parser.add_argument("--first", type=int, default=0)
    parser.add_argument("--jobs", type=int, default=8)
    parser.add_argument("--diagnostics", action="store_true")
    parser.add_argument("--mixed", action="store_true", help="Equip the opponents with Quick Start, Dragons and Heroic.")
    parser.add_argument("--profiles", nargs="+", choices=PROFILES, default=["natural","heroic","paced-95"])
    args = parser.parse_args()
    if args.hands < 1 or args.jobs < 1 or args.first < 0:
        parser.error("hands and jobs must be positive; first must be nonnegative")
    tasks=[(args.godot, name, start, min(128,args.first+args.hands-start),args.diagnostics,args.mixed)
           for start in range(args.first,args.first+args.hands,128) for name in args.profiles]
    groups={k:[] for k in args.profiles}
    with concurrent.futures.ThreadPoolExecutor(args.jobs) as executor:
        for profile, chunk in executor.map(run_chunk,tasks):
            groups[profile].append(chunk)
    print(json.dumps({k:summarize(v) for k,v in groups.items()}, indent=2))

if __name__ == "__main__":
    main()
