"""Play mirrored tables on the production Godot referee, using only its public bot entry points."""
import argparse
import collections
import concurrent.futures
import csv
import json
import math
import os
from pathlib import Path
import statistics
import subprocess

ROOT = Path(__file__).resolve().parents[1]
MODES = ("standard", "hex", "roles")


def engine():
    if os.getenv("GODOT"):
        return os.environ["GODOT"]
    tools = ROOT / "build/windows/tools"
    path = next(tools.glob("Godot_v4.7.2*/Godot_v4.7.2*console.exe"), None)
    return str(path) if path else "godot"


def run_chunk(config, mode, first, size):
    tag = f"{mode}-{first}-{size}"
    log = config.output / (tag + ".log")
    cmd = [config.godot, "--headless", "--path", str(ROOT / "client"), "--log-file",
           str(config.output / (tag + ".godot.log")), "--script", "res://tests/bot_trial.gd",
           "--", mode, str(first), str(size)]
    if config.same_floor:
        cmd.append("same_floor")
    if config.normal_draft:
        cmd.append("normal_draft")
    if config.one_hard:
        cmd.append("one_hard")
    if config.one_normal:
        cmd.append("one_normal")
    if not config.summarize:
        with log.open("wb") as output:
            result = subprocess.run(cmd, cwd=ROOT, stdout=output, stderr=subprocess.STDOUT,
                                    timeout=max(180, 90*size),
                                    creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
        if result.returncode:
            raise RuntimeError(f"Godot failed, see {log}")
    count = 0
    with log.open(encoding="utf-8-sig") as data:
        for line in data:
            if line.startswith("TABLE "):
                count += 1
            elif "ERROR:" in line or "FAIL:" in line:
                raise RuntimeError(f"{line.strip()} in {log}")
    if count != size * config.legs:
        raise RuntimeError(f"Missing results in {log}")
    return log


def percentile(samples, q):
    total = sum(samples.values())
    target = math.ceil(total*q)
    accumulated = 0
    for us, count in sorted(samples.items()):
        accumulated += count
        if accumulated >= target:
            return us/1000
    return None


def estimate(values):
    # Each independent draw of a seed includes both complementary seat
    # assignments and all five hands. Never count those as independent data.
    avg = statistics.mean(values)
    if len(values) == 1:
        return [round(avg, 5), None, None]
    se = statistics.stdev(values)/math.sqrt(len(values))
    return [round(x, 5) for x in (avg, avg-1.96*se, avg+1.96*se)]


class Results:
    def __init__(self, mode, config):
        self.mode = mode
        self.config = config
        self.totals = [collections.Counter(), collections.Counter()]
        self.times = [collections.Counter(), collections.Counter()]
        self.responses = [collections.Counter(), collections.Counter()]
        self.commands = [collections.Counter(), collections.Counter()]
        self.cards = [collections.Counter(), collections.Counter()]
        self.samples = collections.defaultdict(lambda: [collections.Counter(), collections.Counter()])
        self.seats = collections.defaultdict(list)
        self.draws = self.hands = self.tables = 0

    def add(self, row, writer):
        levels, scores, key = row["levels"], row["scores"], row["seed"]
        hard_count = 3 if self.config.one_normal else 4//self.config.legs
        expected_hands = 1 if self.mode=="standard" else 5
        if not (row["mode"]==self.mode and row["same_floor"]==self.config.same_floor
                and row["normal_draft"]==self.config.normal_draft
                and len(levels)==4 and set(levels)=={0,1} and levels.count(1)==hard_count
                and sorted(row["roles"])==([1,2,3,4] if self.mode=="roles" else [0]*4)
                and sum(scores)==0 and len(row["hands"])==expected_hands
                and row["leg"]==len(self.seats[key])):
            raise ValueError(f"Bad table in {self.mode} at seed {key}")
        self.seats[key].append(levels)
        self.tables += 1
        cumulative = [0]*4
        for i, (number, dealer, winner, payer, fan, delta, wall, turns) in enumerate(row["hands"]):
            self.hands += 1
            self.draws += winner<0
            if (not -1<=winner<4 or not -1<=payer<4 or (fan>0)!=(winner>=0)
                    or (payer>=0 and (winner<0 or winner==payer))
                    or len(delta)!=4 or sum(delta)!=0 or dealer!=(number-1)%4
                    or (self.mode!="standard" and number!=i+1)):
                raise ValueError(f"Bad hand in {self.mode} at seed {key}, leg {row['leg']}")
            writer.writerow([self.mode,key,row["leg"],"".join(map(str,levels)),"".join(map(str,row["roles"])),
                             number,dealer,winner,payer,fan,*delta,wall,turns])
            for seat, level in enumerate(levels):
                cumulative[seat] += delta[seat]
                metrics = dict(hands=1, wins=int(winner==seat), paid=int(payer==seat),
                               fan=fan if winner==seat else 0, net=delta[seat],
                               self_draw=int(winner==seat and payer<0),
                               small=int(winner==seat and fan<8))
                self.samples[key][level].update(metrics)
                self.totals[level].update(metrics)
        if cumulative!=scores:
            raise ValueError(f"Hand totals disagree in {self.mode} at {key}")
        for seat, level in enumerate(levels):
            first = (1/scores.count(max(scores))) if scores[seat]==max(scores) else 0
            self.totals[level].update({"tables":1,"first":first})
            self.samples[key][level].update({"tables":1,"first":first})
            self.cards[level].update(row["cards"][seat])
        for level in (0,1):
            self.times[level].update(row["times"][level])
            self.responses[level].update(row["responses"][level])
            self.commands[level].update(row["commands"][level])

    def finish(self):
        if set(self.samples)!=set(range(self.config.seed,self.config.seed+self.config.count)):
            raise ValueError("Wrong seed range")
        for key, assignments in self.seats.items():
            expected = 3 if self.config.one_normal else 1
            if len(assignments)!=self.config.legs or any(sum(pair)!=expected for pair in zip(*assignments)):
                raise ValueError(f"Unbalanced seat rotation at {key}")
        summary = dict(tables=self.tables, hands=self.hands, draws=self.draws)
        for level, name in enumerate(("normal","hard")):
            s = self.totals[level]
            result = dict(s)
            for numerator in ("wins","paid","small","self_draw","net"):
                result[numerator+"_per_hand"] = s[numerator]/s["hands"]
            result.update(mean_fan=s["fan"]/max(s["wins"],1), first_rate=s["first"]/s["tables"],
                          net_per_table=s["net"]/s["tables"], commands=dict(self.commands[level]),
                          picks=dict(self.cards[level]))
            for label, hist in [("decision",self.times[level]),("claim",self.responses[level])]:
                result[label+"_count"] = sum(hist.values())
                for percentile_name in (50,95,99):
                    result[f"{label}_p{percentile_name}_ms"] = percentile(hist, percentile_name/100)
            summary[name] = result
        for key in ("wins","paid","net","first"):
            denom = "tables" if key=="first" else "hands"
            summary[key+"_diff_ci95"] = estimate(
                [h[key]/h[denom]-n[key]/n[denom] for n,h in self.samples.values()])
        return summary


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default=engine())
    parser.add_argument("--modes", nargs="+", choices=MODES, default=list(MODES))
    parser.add_argument("--seed", type=int, default=850000)
    parser.add_argument("--count", type=int, default=12, help="independent seeds per mode")
    parser.add_argument("--jobs", type=int, default=min(4, os.cpu_count() or 1))
    parser.add_argument("--chunk", type=int, default=25)
    parser.add_argument("--same-floor", action="store_true", help="control with original win threshold")
    parser.add_argument("--normal-draft", action="store_true", help="use normal card selection and between-hand strategy on every seat")
    layout = parser.add_mutually_exclusive_group()
    layout.add_argument("--one-hard", action="store_true", help="rotate one hard bot against three normal bots")
    layout.add_argument("--one-normal", action="store_true", help="rotate one normal bot against three hard bots")
    parser.add_argument("--summarize", action="store_true", help="verify and summarize an existing set of logs")
    parser.add_argument("--output", type=Path, default=ROOT / "build/bot-trials/current")
    config = parser.parse_args()
    config.legs = 4 if config.one_hard or config.one_normal else 2
    if min(config.count,config.chunk,config.jobs)<1 or config.seed<0 or len(set(config.modes))!=len(config.modes):
        parser.error("Use positive counts, a nonnegative seed and distinct modes")
    config.output = config.output.resolve()
    config.output.mkdir(exist_ok=True, parents=True)
    results = {mode: Results(mode,config) for mode in config.modes}
    report = dict(seed=config.seed, count=config.count, same_floor=config.same_floor,
                  normal_draft=config.normal_draft, one_hard=config.one_hard,
                  one_normal=config.one_normal, jobs=config.jobs, chunk=config.chunk)
    with concurrent.futures.ThreadPoolExecutor(max_workers=config.jobs) as pool:
        chunks = []
        for mode in config.modes:
            for pos in range(0,config.count,config.chunk):
                size = min(config.chunk,config.count-pos)
                chunks.append((mode,pool.submit(run_chunk,config,mode,config.seed+pos,size)))
        with (config.output/"hands.csv").open("w", newline="", encoding="utf-8") as output:
            writer = csv.writer(output)
            writer.writerow(["mode","seed","leg","hard_mask","roles","hand","dealer","winner","payer","fan",
                             "delta0","delta1","delta2","delta3","wall","turn_decisions"])
            for n, (mode,task) in enumerate(chunks):
                with task.result().open(encoding="utf-8-sig") as data:
                    for line in data:
                        if line.startswith("TABLE "):
                            results[mode].add(json.loads(line[6:]),writer)
                if n%5==0 or n+1==len(chunks):
                    print(f"Checked {n+1}/{len(chunks)} chunks, {sum(s.hands for s in results.values())} hands",flush=True)
    for mode, stats in results.items():
        row = report[mode] = stats.finish()
        print(mode, row["hands"], "hands")
        for name in ("normal","hard"):
            s = row[name]
            print(f"  {name}: wins {s['wins_per_hand']:.2%}, paid {s['paid_per_hand']:.2%}, "
                  f"mean fan {s['mean_fan']:.2f}, net {s['net_per_hand']:+.2f}, "
                  f"first {s['first_rate']:.2%}, decision p50/p95 ms "
                  f"{s['decision_p50_ms']}/{s['decision_p95_ms']}")
        print("  hard minus normal, estimate/95% limits:",row["net_diff_ci95"])
    (config.output/"summary.json").write_text(json.dumps(report,indent=2,ensure_ascii=False)+"\n",encoding="utf-8")


if __name__=="__main__":
    main()
