"""Run with python tools/test_android_perf.py. All device data is synthetic."""
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
import zipfile

import android_perf as perf


class AndroidPerfTest(unittest.TestCase):
    def test_device_selection_and_emulator_opt_in(self):
        with patch.object(perf, "adb_path", return_value="adb"), patch.object(perf, "run") as run:
            run.return_value = "device-a\tunauthorized\n"
            with self.assertRaisesRegex(RuntimeError, "授权"):
                perf.device(None, False)
            run.return_value = "device-a\tdevice\ndevice-b\tdevice\n"
            with self.assertRaisesRegex(RuntimeError, "serial"):
                perf.device(None, False)
            run.side_effect = lambda *cmd: {"devices": "localhost:5555\tdevice", "ro.hardware": "ranchu"}.get(
                cmd[-1], ""
            )
            with self.assertRaisesRegex(RuntimeError, "模拟器"):
                perf.device(None, False)
            command, info = perf.device("localhost:5555", True)
            self.assertEqual(command[-1], "localhost:5555")
            self.assertTrue(info["emulator"])

    def test_does_not_install_release_or_similarly_named_package(self):
        with tempfile.TemporaryDirectory() as tmp, patch.object(perf, "OUT", Path(tmp)), patch.object(
            perf, "run"
        ) as run:
            for suffix in ("", ".perf.extra"):
                with zipfile.ZipFile(Path(tmp) / "benchmark.apk", "w") as z:
                    z.writestr("AndroidManifest.xml", ("com.zhujian.mahjong" + suffix + "\0").encode("utf-16le"))
                    z.writestr("assets/benchmark.gdc", b"")
                    z.writestr("assets/project.binary", b"benchmark.tscn")
                with self.assertRaisesRegex(RuntimeError, "独立"):
                    perf.benchmark(["adb"], {}, "benchmark", Path(tmp) / "out")
                run.assert_not_called()

    def test_memory_formats(self):
        self.assertEqual(
            perf.memory_sample("70.5 0\nVmHWM: 1440 kB\nTOTAL PSS: 512 TOTAL RSS: 1000"),
            {"uptime_s": 70.5, "pss_kb": 512, "rss_kb": 1000, "rss_peak_kb": 1440},
        )
        self.assertEqual(perf.memory_sample("51 2\n  TOTAL    1320   960\n")["pss_kb"], 1320)
        self.assertEqual(perf.memory_sample("51 2\nVmRSS: 1460 kB\n")["rss_kb"], 1460)
        self.assertNotIn("pss_kb", perf.memory_sample("3 1\nPermission Denial"))

    def test_surface_filter(self):
        name = f"SurfaceView[{perf.PACKAGE}/Game](BLAST)#24"
        self.assertEqual(perf.surface_layer("SurfaceView[other]\nBackground for " + name + "\n" + name), name)
        self.assertIsNone(perf.surface_layer("SurfaceView[com.zhujian.mahjong/Game]"))
        self.assertEqual(perf.present_times("16666666\n1 19 3\n4 19 5\n0 0 0\n1 9223372036854775807 2"), {19})

    def setUp(self):
        self.memory = [{"uptime_s": 4500, "pss_kb": 1024}, {"uptime_s": 4501, "pss_kb": 3072}]
        self.times = set()
        self.log = ["0.01 E godot : WARNING: test warning"]

        def emit(t, event, **values):
            self.log.append(f"{t} I godot : ZJPERF " + json.dumps(dict(event=event, **values), separators=(",", ":")))

        emit(0.1, "device", engine="godot", renderer="gles", resolution="(1440,900)", refresh_hz=60)
        films = [str(i) for i in range(15)]
        for t, name in enumerate([*perf.SCENES, *("film_" + s for s in films)], 1):
            emit(t, "start", name=name)
            emit(t + 0.1, "frames", us=[16000, 16000])
            emit(t + 0.1, "frames", us=[52000, 16000])
            extra = {}
            if name.endswith("_turn"):
                extra.update(discards=[0, 1, 2, 3], motion_paused=False)
            if name.startswith("film_"):
                extra.update(playhead_gap_us=30000, source_s=2.25, position_s=2.22)
            if name == "catalog":
                extra.update(page_us=[41000] + [35000] * 6)
            emit(t + 0.11, "end", name=name, count=4, texture_bytes=2**20, texture_peak_bytes=2**21, **extra)
            self.times.update(t * 10**9 + 16_000_000 * i for i in range(1, 5))
        emit(33, "measured")
        for title in films:
            emit(34, "decoded", name=title, hashes=[1, 2])
        emit(35, "done", failures=0)

    def test_report_and_presentation_coverage(self):
        log = "\n".join(self.log)
        r = perf.summarize(log, self.memory, self.times)
        self.assertEqual(r["peak"], {"pss_mib": 3, "texture_mib": 2})
        self.assertEqual(r["groups"]["turns"]["render"]["over_50ms"], 3)
        self.assertEqual(r["groups"]["films"]["display"]["n"], 15 * 3)
        self.assertEqual(r["phases"]["menu"]["render"]["p95_ms"], 52)
        self.assertEqual(r["phases"]["menu"]["render"]["fps"], 40)
        self.assertEqual(r["warnings"], ["test warning"])
        r["device"].update(emulator=True, model="test", android="11", abi="x86_64")
        r.update(apk="benchmark", apk_bytes=2**20, sha256="example")
        summary = perf.summary_markdown([dict(r, apk="baseline"), r])
        self.assertIn("模拟器", summary)
        self.assertIn("三桌一巡汇总 | benchmark | 40.00", summary)
        with self.assertRaisesRegex(RuntimeError, "分辨率"):
            perf.summary_markdown([r, dict(r, device=dict(r["device"], resolution="(800,600)"))])
        partial = perf.summarize(log, self.memory, sorted(self.times)[:2])
        self.assertNotIn("display", partial["phases"]["menu"])
        self.assertNotIn("display", partial["groups"]["films"])

    def test_summary_belongs_in_docs_with_the_run_timestamp(self):
        device = {"emulator": True, "model": "test", "abi": "x86_64"}
        with tempfile.TemporaryDirectory() as tmp, patch.object(perf, "ROOT", Path(tmp)), \
                patch.object(perf, "OUT", Path(tmp) / "build/android-perf"), \
                patch.object(perf, "device", return_value=([], device)), \
                patch.object(perf, "benchmark") as benchmark, patch("sys.argv", ["android_perf"]), \
                patch.object(perf, "summary_markdown", return_value="校对\n"), patch("builtins.print"):
            perf.main()
            run = benchmark.call_args.args[-1].parent
            report = Path(tmp) / "docs/本地记录/Android" / (run.name + ".md")
            self.assertEqual(report.read_text(encoding="utf8"), "校对\n")
            self.assertFalse((run / "summary.md").exists())

    def test_incomplete_or_failed_run_rejected(self):
        log = "\n".join(self.log)
        for invalid in [
            "\n".join(self.log[:-1]),
            log + "\nE godot : SCRIPT ERROR: failed",
            log.replace('"count":4', '"count":5', 1),
            log.replace("[1,2]", "[1,1]", 1),
            log.replace("[0,1,2,3]", "[0,1]", 1),
            log.replace('"position_s":2.22', '"position_s":0', 1),
        ]:
            with self.assertRaises(RuntimeError):
                perf.summarize(invalid, self.memory, self.times)
        with self.assertRaisesRegex(RuntimeError, "PSS"):
            perf.summarize(log, [], self.times)


if __name__ == "__main__":
    unittest.main()
