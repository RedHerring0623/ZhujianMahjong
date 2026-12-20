"""Run the isolated release-mode benchmark over adb. No UI input or system setting changes."""
import argparse
from datetime import datetime
import hashlib
import json
import math
import os
from pathlib import Path
import re
import shlex
import shutil
import statistics
import subprocess
import time
import zipfile


ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "build/android-perf"
PACKAGE = "com.zhujian.mahjong.perf"
SCENES = (
    "menu_open",
    "menu",
    "catalog",
    "characters",
    "lake_open",
    "lake_idle",
    "lake_turn",
    "rain_open",
    "rain_idle",
    "rain_turn",
    "skills",
    "settlement",
    "dusk_open",
    "dusk_idle",
    "dusk_turn",
    "gallery_open",
)
LABELS = {
    "menu": "首页",
    "catalog": "图鉴",
    "characters": "选角",
    "lake_idle": "湖景静置",
    "lake_turn": "湖景一巡",
    "rain_idle": "雨景静置",
    "rain_turn": "雨景一巡",
    "dusk_idle": "晚渡静置",
    "dusk_turn": "晚渡一巡",
    "skills": "技能",
    "settlement": "结算",
    "turns": "三桌一巡汇总",
    "films": "15 部影片汇总",
}


def adb_path():
    choices = [os.getenv("ADB"), shutil.which("adb"), ROOT / "build/android/sdk/platform-tools/adb.exe"]
    for home in (os.getenv("ANDROID_HOME"), os.getenv("ANDROID_SDK_ROOT"), Path.home() / "AppData/Local/Android/Sdk"):
        if home:
            choices.append(Path(home) / "platform-tools" / ("adb.exe" if os.name == "nt" else "adb"))
    for path in choices:
        if path and Path(path).is_file():
            return str(path)
    raise RuntimeError("未找到 adb，请设置 ADB 环境变量或先生成性能测试包。")


def run(*args, timeout=20):
    result = subprocess.run(args, capture_output=True, encoding="utf8", errors="replace", timeout=timeout)
    if result.returncode:
        raise RuntimeError(result.stderr.strip() or result.stdout.strip() or f"{args[0]} 执行失败")
    return result.stdout.strip()


def device(serial, allow_emulator):
    adb = adb_path()
    devices = re.findall(r"^(\S+)\s+device\b", run(adb, "devices"), re.M)
    if not devices:
        raise RuntimeError("没有已授权的 Android 设备，请用 adb devices 检查 USB 调试授权。")
    if serial not in devices and (serial or len(devices) != 1):
        raise RuntimeError("请用 --serial 选择一台已连接且已授权的设备。")
    serial = serial or devices[0]
    cmd = [adb, "-s", serial]
    info = {
        key: run(*cmd, "shell", "getprop", prop)
        for key, prop in (
            ("model", "ro.product.model"),
            ("android", "ro.build.version.release"),
            ("abi", "ro.product.cpu.abi"),
            ("qemu", "ro.kernel.qemu"),
            ("boot_qemu", "ro.boot.qemu"),
            ("hardware", "ro.hardware"),
        )
    }
    info["emulator"] = (
        serial.startswith("emulator-")
        or "1" in (info["qemu"], info["boot_qemu"])
        or info["hardware"].startswith(("ranchu", "goldfish"))
        or "sdk_" in info["model"].lower()
    )
    if info["emulator"] and not allow_emulator:
        raise RuntimeError("检测到模拟器。仅做模拟器对照时请加 --allow-emulator。")
    return cmd, info


def memory_sample(text):
    row = {"uptime_s": float(text.split()[0])}
    for key, pattern in (
        ("pss_kb", r"TOTAL PSS:\s*(\d+)|^\s*TOTAL\s+(\d+)"),
        ("rss_kb", r"TOTAL RSS:\s*(\d+)|VmRSS:\s*(\d+)"),
        ("rss_peak_kb", r"VmHWM:\s*(\d+)"),
    ):
        match = re.search(pattern, text, re.M)
        if match:
            row[key] = int(match[match.lastindex])
    return row


def present_times(text):
    # SurfaceFlinger --latency returns requested, actual and ready times in ns.
    times = set()
    for line in text.splitlines():
        parts = line.split()
        if len(parts) == 3 and parts[1].isdigit() and 0 < int(parts[1]) < 2**63 - 1:
            times.add(int(parts[1]))
    return times


def surface_layer(text):
    layers = [s.strip() for s in text.splitlines() if PACKAGE in s and "SurfaceView" in s and "Background" not in s]
    return next((s for s in layers if "BLAST" in s), layers[0] if layers else None)


def stats(ms):
    if not ms:
        return {}
    ms = sorted(ms)
    return {
        "n": len(ms),
        "fps": round(1000 / statistics.mean(ms), 2),
        "p50_ms": round(statistics.median(ms), 2),
        "p95_ms": round(ms[math.ceil(len(ms) * 0.95) - 1], 2),
        "p99_ms": round(ms[math.ceil(len(ms) * 0.99) - 1], 2),
        "max_ms": round(ms[-1], 2),
        "over_33ms": sum(x > 1000 / 30 for x in ms),
        "over_50ms": sum(x > 50 for x in ms),
    }


def summarize(log, memory, presented):
    phases, decoded, failures = {}, set(), []
    device_info, current, frames = {}, "", []
    groups = {"turns": [], "films": []}
    warnings = []
    measured = None
    done = False
    for line in log.splitlines():
        # Godot writes warnings and their stack traces to Android's error channel too.
        if "WARNING:" in line:
            warnings.append(line.split("WARNING:", 1)[1].strip())
        if "ERROR:" in line or "FATAL:" in line:
            failures.append(line)
        if "ZJPERF " not in line:
            continue
        stamp = float(line.split()[0])
        data = json.loads(line.split("ZJPERF ", 1)[1])
        event = data.pop("event")
        if event == "device":
            device_info = data
        elif event == "start":
            if current or data["name"] in phases or measured is not None:
                raise RuntimeError("测量场景重复或缺少结束记录")
            current, start, frames = data["name"], stamp, []
        elif event == "frames":
            if not current or not all(isinstance(v, int) and v > 0 for v in data["us"]):
                raise RuntimeError("帧间隔记录无效")
            frames.extend(data["us"])
        elif event == "end":
            if current != data["name"] or not frames or data["count"] != len(frames) or stamp < start:
                raise RuntimeError(f"帧记录不完整，场景 {data['name']}")
            ms = [us / 1000 for us in frames]
            data.update(start=start, end=stamp, render=stats(ms))
            data["texture_mib"] = round(data.pop("texture_bytes") / 2**20, 2)
            data["texture_peak_mib"] = round(data.pop("texture_peak_bytes") / 2**20, 2)
            times = sorted(t for t in presented if start * 1e9 <= t <= stamp * 1e9)
            data["presents"] = len(times)
            display = []
            if len(times) >= 2 and len(times) >= 0.8 * len(frames):
                display = [(b - a) / 1e6 for a, b in zip(times, times[1:])]
                data["display"] = stats(display)
            if current.endswith("_turn"):
                if data.get("discards") != [0, 1, 2, 3]:
                    failures.append(f"{current} 没有按顺序完成四家出牌")
                groups["turns"].append((ms, display))
            elif current.startswith("film_"):
                if data["source_s"] <= 0 or data["position_s"] <= data["source_s"] - 0.45:
                    failures.append(f"{current} 没有播到片尾")
                groups["films"].append((ms, display))
            elif current == "catalog":
                if len(data.get("page_us", [])) != 7 or min(data["page_us"]) <= 0:
                    failures.append("图鉴页数或耗时不完整")
            phases[current] = data
            current = ""
        elif event == "failure":
            failures.append(data["message"])
        elif event == "measured":
            measured = stamp
        elif event == "decoded":
            if measured is not None and len(set(data["hashes"])) == 2:
                decoded.add(data["name"])
        elif event == "done":
            done = True
            if data["failures"]:
                failures.append(f"{data['failures']} 项断言未通过")
    films = {k[5:] for k in phases if k.startswith("film_")}
    if (
        not device_info
        or current
        or not done
        or measured is None
        or len(films) != 15
        or films != decoded
        or not set(SCENES) <= phases.keys()
    ):
        failures.append("缺少测量场景或短片解码记录")
    if failures:
        raise RuntimeError("\n".join(failures[:5]))
    peaks = {}
    for key in ("pss_kb", "rss_kb", "rss_peak_kb"):
        # /proc/uptime may include time spent suspended. Stop on the measured
        # marker in collect() instead of comparing it with logcat's monotonic clock.
        values = [m[key] for m in memory if key in m]
        if values:
            peaks[key.replace("_kb", "_mib")] = round(max(values) / 1024, 2)
    if "pss_mib" not in peaks:
        raise RuntimeError("没有采到 Android 进程 PSS，请检查 dumpsys meminfo 权限和日志时钟。")
    peaks["texture_mib"] = max(p["texture_peak_mib"] for p in phases.values())
    # Aggregate individual intervals. Never count idle gaps between scenes.
    totals = {}
    for name, parts in groups.items():
        totals[name] = {"render": stats([v for ms, _ in parts for v in ms])}
        if all(display for _, display in parts):
            totals[name]["display"] = stats([v for _, display in parts for v in display])
    return {
        "device": device_info,
        "peak": peaks,
        "phases": phases,
        "groups": totals,
        "decoded": len(decoded),
        "warnings": warnings,
    }


def collect(cmd, pid, folder):
    path = folder / "events.log"
    memory, presented = [], set()
    layer = None
    misses = 0
    with path.open("wb") as log:
        reader = subprocess.Popen(
            [*cmd, "logcat", "--pid=" + pid, "-v", "threadtime", "-v", "monotonic", "-v", "usec", "godot:I", "*:S"],
            stdout=log,
            stderr=subprocess.DEVNULL,
        )
        try:
            deadline = time.monotonic() + 210
            while time.monotonic() < deadline:
                text = path.read_text(encoding="utf8", errors="replace")
                if '"event":"done"' in text:
                    break
                if (
                    "SCRIPT ERROR:" in text
                    or "FATAL:" in text
                    or reader.poll() is not None
                    or '"event":"failure"' in text
                ):
                    raise RuntimeError(f"测试进程或 logcat 中断，请检查 {path}")
                measured = '"event":"measured"' in text
                if not measured:
                    sample = run(
                        *cmd,
                        "shell",
                        f"cat /proc/uptime; dumpsys meminfo {pid}; "
                        f"grep -E '^Vm(HWM|RSS):' /proc/{pid}/status 2>/dev/null || true",
                    )
                    if "No process found" in sample:
                        raise RuntimeError(f"测试应用已退出，请检查 {path}")
                    if '"event":"measured"' not in path.read_text(encoding="utf8", errors="replace"):
                        memory.append(memory_sample(sample))
                # Some Android builds do not expose presentation timestamps.
                # Missing display samples must never become estimated frame rates.
                if misses < 6 and (layer or not measured):
                    try:
                        if not layer:
                            layer = surface_layer(run(*cmd, "shell", "dumpsys SurfaceFlinger --list", timeout=5))
                        times = set()
                        if layer:
                            query = "dumpsys SurfaceFlinger --latency " + shlex.quote(layer)
                            times = present_times(run(*cmd, "shell", query, timeout=5))
                        presented.update(times)
                        misses = 0 if times else misses + 1
                        if not times or measured:
                            layer = None
                    except (RuntimeError, subprocess.TimeoutExpired):
                        misses = 6
                time.sleep(0.55)
            else:
                raise RuntimeError(f"超时，测试未完成，请检查 {path}")
        finally:
            reader.terminate()
            reader.wait(timeout=10)
            (folder / "samples.json").write_text(
                json.dumps({"memory": memory, "present_ns": sorted(presented)}), encoding="utf8"
            )
    return summarize(text, memory, presented)


def benchmark(cmd, info, name, folder):
    apk = OUT / (name + ".apk")
    with zipfile.ZipFile(apk) as z:
        if (
            PACKAGE.encode("utf-16le") + b"\x00\x00" not in z.read("AndroidManifest.xml")
            or "assets/benchmark.gdc" not in z.namelist()
            or b"benchmark.tscn" not in z.read("assets/project.binary")
        ):
            raise RuntimeError("只能安装独立性能测试包。")
    folder.mkdir(parents=True)
    print(f"正在测试 {name}，结果目录 {folder}", flush=True)
    output = run(*cmd, "install", "-r", apk, timeout=180)
    if "Success" not in output:
        raise RuntimeError(output)
    run(*cmd, "shell", "am", "force-stop", PACKAGE)
    try:
        run(*cmd, "shell", "am", "start", "-W", "-n", PACKAGE + "/com.godot.game.GodotAppLauncher", timeout=60)
        pid = run(*cmd, "shell", "pidof", PACKAGE)
        if not pid.isdigit():
            raise RuntimeError("未找到测试进程。")
        result = collect(cmd, pid, folder)
    finally:
        run(*cmd, "shell", "am", "force-stop", PACKAGE)
    result["device"].update(info)
    result.update(apk=name, apk_bytes=apk.stat().st_size)
    with apk.open("rb") as f:
        h = hashlib.sha256()
        for chunk in iter(lambda: f.read(2**20), b""):
            h.update(chunk)
        result["sha256"] = h.hexdigest()
    (folder / "report.json").write_text(json.dumps(result, ensure_ascii=False, indent=2), encoding="utf8")
    print(f"通过 {result['decoded']} 部短片，峰值（MiB）{result['peak']}", flush=True)
    return result


def summary_markdown(reports):
    device_info = reports[0]["device"]
    if any(r["device"] != device_info for r in reports):
        raise RuntimeError("设备、分辨率或刷新率发生变化，不能合并统计。")
    variants = {}
    for report in reports:
        runs = variants.setdefault(report["apk"], [])
        if runs and runs[0]["sha256"] != report["sha256"]:
            raise RuntimeError("测试期间 APK 已变化，不能合并统计。")
        runs.append(report)
    d = device_info
    kind = "模拟器" if d["emulator"] else "Android 设备"
    lines = [
        "# 竹间麻将 Android 性能记录",
        "",
        f'{kind} · {d["model"]} · Android {d["android"]} · {d["abi"]} · {d["resolution"]} · {d["refresh_hz"]:.2f} Hz',
        f'{d["engine"]} · {d["renderer"]}',
        "",
        "各列取同一版本各轮中位数。各轮都完成三种桌景的四家出牌和 15 部影片的播放、解码验证。",
        "",
        "| 包 | 轮数 | APK MiB | 首页加载 ms | 图鉴首屏 ms | 后续翻页 ms | 首次牌桌 ms | PSS 峰值 MiB | RSS 峰值 MiB | VmHWM MiB | 纹理峰值 MiB |",
        "| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |",
    ]

    def median(runs, metric):
        values = [metric(r) for r in runs]
        return "—" if None in values else f"{statistics.median(values):.2f}"

    def row(cells):
        lines.append("| " + " | ".join(map(str, cells)) + " |")

    for name, runs in variants.items():
        row(
            [
                name,
                len(runs),
                median(runs, lambda r: r["apk_bytes"] / 2**20),
                median(runs, lambda r: r["phases"]["menu_open"]["render"]["max_ms"]),
                median(runs, lambda r: r["phases"]["catalog"]["page_us"][0] / 1000),
                median(runs, lambda r: statistics.median(r["phases"]["catalog"]["page_us"][1:]) / 1000),
                median(runs, lambda r: r["phases"]["lake_open"]["render"]["max_ms"]),
                *(median(runs, lambda r: r["peak"].get(k)) for k in ("pss_mib", "rss_mib", "rss_peak_mib", "texture_mib")),
            ]
        )
    lines.extend(
        [
            "",
            "首页加载从测试脚本开始实例化计到首帧。PSS、RSS 为进程采样峰值，纹理为 Godot 计时段内逐帧统计，三者不可相加。",
            "",
            "| 场景 | 包 | 渲染 FPS | P95 ms | P99 ms | >50 ms 帧数 | 呈现 FPS | 呈现 P95 ms |",
            "| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |",
        ]
    )
    scenes = dict(LABELS)
    scenes.update({s: s[5:] for s in reports[0]["phases"] if s.startswith("film_")})
    for key, label in scenes.items():
        for name, runs in variants.items():
            samples = [r["groups" if key in r["groups"] else "phases"][key] for r in runs]
            row(
                [
                    label,
                    name,
                    *(median(samples, lambda s: s["render"][k]) for k in ("fps", "p95_ms", "p99_ms", "over_50ms")),
                    *(median(samples, lambda s: s.get("display", {}).get(k)) for k in ("fps", "p95_ms")),
                ]
            )
    lines.extend(
        [
            "",
            "渲染取 Godot 绘制结束间隔，呈现取 SurfaceFlinger 时间戳。缺少权限或覆盖率低于 80% 时显示 —。",
            "影片列记录界面帧间隔，包含组内切换影片的开销。解码检查在计时后单独执行。",
            "",
        ]
    )
    for name, runs in variants.items():
        gap = max(v["playhead_gap_us"] for r in runs for k, v in r["phases"].items() if k.startswith("film_"))
        pauses = sum(
            r["phases"][f"{theme}_turn"]["motion_paused"] for r in runs for theme in ("lake", "rain", "dusk")
        )
        lines.append(f"- {name} 的播放位置最长未推进 {gap/1000:.2f} ms，有 {pauses} 巡结束时桌景处于自动暂停状态。")
    for warning in sorted({w for r in reports for w in r["warnings"]}):
        lines.append(f"- 引擎警告 `{warning}`")
    return "\n".join(lines) + "\n"


def main():
    p = argparse.ArgumentParser(description="安装独立性能测试包，采集 Android 牌桌、结算和短片数据")
    p.add_argument("--serial", help="adb devices 中的设备号")
    p.add_argument("--allow-emulator", action="store_true", help="允许使用模拟器，报告会标明设备类型")
    p.add_argument("--mode", choices=["baseline", "benchmark", "compare"], default="benchmark",
                   help="默认测当前包，compare 每轮交替测试对照包和当前包")
    p.add_argument("--runs", type=int, default=1, help="每个包的运行轮数，默认 1 轮")
    args = p.parse_args()
    if args.runs < 1:
        p.error("--runs 必须为正数")
    cmd, info = device(args.serial, args.allow_emulator)
    print("模拟器" if info["emulator"] else "Android 设备", info["model"], info["abi"], flush=True)
    folder = OUT / datetime.now().strftime("%Y%m%d-%H%M%S")
    names = ["baseline", "benchmark"] if args.mode == "compare" else [args.mode]
    reports = []
    for i in range(args.runs):
        for name in names:
            reports.append(benchmark(cmd, info, name, folder / f"{i+1}-{name}"))
        names.reverse()
    report = ROOT / "docs" / "本地记录" / "Android" / (folder.name + ".md")
    report.parent.mkdir(parents=True, exist_ok=True)
    report.write_text(summary_markdown(reports), encoding="utf8")
    print(f"汇总报告 {report}")


if __name__ == "__main__":
    try:
        main()
    except (OSError, KeyError, RuntimeError, ValueError, subprocess.SubprocessError, zipfile.BadZipFile) as error:
        raise SystemExit(f"性能测试失败，{error}") from None
