"""Run with python packaging/test_client_build.py (no editor, network or real credentials)."""
import hashlib
import io
import json
import os
from pathlib import Path
import struct
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch
import zipfile

from client_build import archive, native_sources, run_godot, server_url, stage_project, write_presets


class ClientBuildTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.cfg = Path(tmp.name) / "override.cfg"

    def test_valid_addresses(self):
        for value in ["http://192.168.1.2:8080", "https://example.org", "https://[2001:db8::1]:65535"]:
            with self.subTest(value=value):
                self.cfg.write_text(f'[online]\nserver_url="{value}/" ; 测试\n', encoding="utf-8-sig")
                self.assertEqual(server_url(self.cfg), value)

    def test_android_imports_are_confined_to_staging(self):
        from android_tools import mobile_textures
        from client_build import CLIENT
        project = self.cfg.parent / "mobile"
        stage_project(project, "http://127.0.0.1:8080", [])
        mobile_textures(project)
        for asset in ("ink/cards1.webp", "ink/cards22.webp", "characters/drummer.webp",
                      "characters/chime.webp", "settlement/moon.webp"):
            path = f"assets/{asset}.import"
            self.assertIn("compress/mode=2", (project/path).read_text(encoding="utf8"))
            self.assertIn("compress/mode=0", (CLIENT/path).read_text(encoding="utf8"))
        for image,limit in (("calls",768), ("brush",1296), ("title",1296)):
            path = f"assets/ink/{image}.png.import"
            self.assertIn(f"process/size_limit={limit}", (project/path).read_text(encoding="utf8"))
            self.assertIn("process/size_limit=0", (CLIENT/path).read_text(encoding="utf8"))
        for asset in ("tiles/hongkong.png", "tiles/jade.png", "ink/lake.png",
                      "characters/poses/weaver_action.webp", "characters/poses/chime_victory.webp"):
            path = f"assets/{asset}.import"
            self.assertEqual((project/path).read_bytes(), (CLIENT/path).read_bytes())

    def test_performance_entry_is_isolated(self):
        from build_android_perf import PACKAGE, prepare
        project = self.cfg.parent
        presets = project/"export_presets.cfg"
        settings = project/"project.godot"
        presets.write_text('package/unique_name="com.zhujian.mahjong"\npackage/name="竹间麻将"', encoding="utf8")
        settings.write_text('run/main_scene="res://menu.tscn"', encoding="utf8")
        prepare(project)
        self.assertIn(f'package/unique_name="{PACKAGE}"', presets.read_text(encoding="utf8"))
        self.assertIn('run/main_scene="res://benchmark.tscn"', settings.read_text(encoding="utf8"))
        self.assertTrue((project/"benchmark.gd").is_file())
        self.assertTrue((project/"benchmark.tscn").is_file())

    def test_rejects_missing_or_ambiguous_address(self):
        with self.assertRaisesRegex(RuntimeError, "override.cfg"):
            server_url(self.cfg)
        for value in ["", "http://", "server:8080", "ftp://example.org", "http://user:p@server",
                      "http://999.0.0.1", "http://example.org:0", "http://example.org:65536",
                      "https://example.org/api", "https://example.org/?x=1", "http://a b", 123]:
            with self.subTest(value=value):
                self.cfg.write_text(f'[online]\nserver_url={json.dumps(value)}\n', encoding="utf-8")
                with self.assertRaisesRegex(RuntimeError, "server_url"):
                    server_url(self.cfg)
        for config in ["[other]\nserver_url=\"https://example.org\"", "[online]\nserver_url=invalid",
                       "[DEFAULT]\nserver_url=\"https://example.org\"\n[online]",
                       "[online]\nserver_url=\"https://foo\"\nserver_url=\"https://bar\""]:
            self.cfg.write_text(config, encoding="utf-8")
            with self.assertRaisesRegex(RuntimeError, "server_url"):
                server_url(self.cfg)

    def test_only_address_is_embedded(self):
        self.cfg.write_text('[online]\nserver_url="https://example.org:443/"\n[private]\nother="secret"',
                            encoding="utf-8")
        project = self.cfg.parent / "game"
        stage_project(project, server_url(self.cfg), [])
        settings = (project / "project.godot").read_text(encoding="utf-8")
        self.assertIn('[online]\nserver_url="https://example.org:443"', settings)
        self.assertNotIn("secret", settings)
        self.assertFalse((project / "override.cfg").exists())
        self.assertTrue((project / "local_room.tscn").is_file())
        self.assertTrue((project / "game/match_state.gd").is_file())
        self.assertTrue((project / "ui/local_history.gd").is_file())
        self.assertTrue((project / "tests/local_room_test.gd").is_file())
        self.assertTrue((project / "game/augments/catalog.json").is_file())
        self.assertTrue((project / "game/augments/rules.json").is_file())
        self.assertTrue((project / "game/augments/draft.json").is_file())
        self.assertTrue((project / "ui/augment_gallery.gd").is_file())
        for name in ["ui/augment_search.gd", "ui/fan_book.gd", "game/fan_examples.gd",
                     "game/bots/hard.gd", "game/bots/draft_bot.gd", "game/bots/resources.gd",
                     "tests/bot_routes_test.gd", "tests/fan_book_test.gd", "tests/augment_match_test.gd"]:
            self.assertTrue((project / name).is_file(), name)
        for number in range(16, 23):
            self.assertTrue((project / f"assets/ink/cards{number}.webp").is_file())
        self.assertFalse(list(project.rglob("*augment_editor*")))
        self.assertFalse((project / "mods").exists())

    @patch("builtins.print")
    @patch("client_build.run", side_effect=subprocess.CalledProcessError(35, "curl.exe"))
    @patch("client_build.urlopen")
    def test_https_retry_still_checks_the_pinned_digest(self, fetch, _run, _print):
        data = io.BytesIO()
        with zipfile.ZipFile(data, "w") as package:
            package.writestr("tool", b"test")
        digest = hashlib.sha256(data.getvalue()).hexdigest()
        fetch.side_effect = [io.BytesIO(b"broken"), io.BytesIO(data.getvalue())]
        args = ("https://example.org/tool.zip", "tool.zip", digest, self.cfg.parent)
        with self.assertRaisesRegex(RuntimeError, "校验失败"):
            archive(*args)
        self.assertFalse((self.cfg.parent / "tool.zip").exists())
        with archive(*args) as package:
            self.assertEqual(package.read("tool"), b"test")

    @patch("client_build.archive", side_effect=AssertionError("unexpected download"))
    def test_native_sources_reuse_the_shared_cache_and_respect_override(self, _archive):
        tools = self.cfg.parent
        bindings = tools / "godot-cpp/godot-cpp-714c9e2c165db2dcb7e6ea57e62a04204d3cfbfa"
        sqlite = tools / "sqlite-3550000/sqlite-amalgamation-3550000"
        for file in (bindings / "CMakeLists.txt", sqlite / "sqlite3.c"):
            file.parent.mkdir(parents=True)
            file.touch()
        with patch("client_build.TOOLS", tools), patch.dict(os.environ, GODOT_CPP_SOURCE=""):
            self.assertEqual(native_sources(), (bindings, sqlite))
            os.environ["GODOT_CPP_SOURCE"] = "custom-bindings"
            self.assertEqual(native_sources(), ("custom-bindings", sqlite))

    def test_template_is_only_assigned_to_the_requested_platform(self):
        for index in (0, 1):
            write_presets(self.cfg.parent, index, Path("templates/release"))
            settings = (self.cfg.parent / "export_presets.cfg").read_text(encoding="utf-8")
            self.assertEqual(settings.count("custom_template/release"), 1)
            self.assertEqual(settings.count("game/augments/*.json"), 2)
            self.assertIn(f'[preset.{index}.options]\ncustom_template/release="templates/release"', settings)

    @patch("builtins.print")
    @patch("client_build.subprocess.run")
    def test_godot_must_complete_without_script_errors(self, command, _output):
        for result in ["SCRIPT ERROR: broken\n0 failures.", "partial", "\x1b[31mERROR:\x1b[0m import failed\n0 failures."]:
            command.return_value = subprocess.CompletedProcess([], 0, result)
            with self.assertRaisesRegex(RuntimeError, r"Godot.*test\.gd"):
                run_godot("godot", self.cfg.parent, "--script", "test.gd", expect="0 failures.")
        command.return_value = subprocess.CompletedProcess([], -1073741819, "CrashHandlerException: signal 11")
        with self.assertRaisesRegex(RuntimeError, "local_store_test.gd"):
            run_godot("godot", self.cfg.parent, "--script", "res://tests/local_store_test.gd")
        command.return_value = subprocess.CompletedProcess([], 0, "0 failures.")
        run_godot("godot", self.cfg.parent, "--script", "test.gd", expect="0 failures.")


@unittest.skipUnless(sys.platform == "win32", "Windows EXE builder")
class WindowsBuildTest(unittest.TestCase):
    @patch("build_windows.time.sleep")
    def test_exe_replace_retries_a_short_lock_and_keeps_previous_release(self, wait):
        from build_windows import replace_exe
        with tempfile.TemporaryDirectory() as tmp:
            source, dest = Path(tmp) / "new.exe", Path(tmp) / "game.exe"
            source.write_bytes(b"new")
            dest.write_bytes(b"old")
            replace = Path.replace

            def locked_once(path, target):
                if not wait.called:
                    raise PermissionError
                return replace(path, target)

            with patch.object(Path, "replace", locked_once):
                self.assertEqual(replace_exe(source, dest), dest)
            wait.assert_called_once()
            self.assertEqual(dest.read_bytes(), b"new")
            source.write_bytes(b"next")
            with patch.object(Path, "replace", side_effect=PermissionError), self.assertRaises(PermissionError):
                replace_exe(source, dest)
            self.assertEqual(dest.read_bytes(), b"new")


@unittest.skipUnless(sys.platform == "win32", "Windows APK builder")
class AndroidBuildTest(unittest.TestCase):
    def setUp(self):
        import build_android
        self.build = build_android
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.folder = Path(tmp.name)

    def test_export_leaves_connected_devices_available(self):
        with patch.object(self.build, "stage_project"), patch.object(self.build, "mobile_textures"), \
                patch.object(self.build, "write_presets"), patch.object(self.build, "copy_licenses"):
            _, env = self.build.stage_android(self.folder, None, self.folder, self.folder, [], "http://127.0.0.1")
        settings = next((Path(env["APPDATA"]) / "Godot").glob("editor_settings-*.tres"))
        self.assertTrue(settings.is_relative_to(self.folder))
        self.assertIn("export/android/shutdown_adb_on_exit = false", settings.read_text(encoding="utf8"))

    @patch("builtins.print")
    @patch("android_tools.time.sleep")
    def test_locked_extracted_directory_is_retried(self, wait, _print):
        import android_tools as tools
        source = self.folder / "ndk.zip"
        with zipfile.ZipFile(source, "w") as package:
            package.writestr("ndk/bin/tool", b"test")
        target = self.folder / "installed"
        rename = Path.rename

        def locked_once(path, destination):
            if not wait.called:
                raise PermissionError
            return rename(path, destination)

        with patch.object(tools, "BUILD", self.folder), patch.object(tools, "TOOLS", self.folder), \
                patch.object(Path, "rename", locked_once):
            tools.install(target, "bin/tool", source.name, tools.sha256(source), "ndk")
        self.assertEqual(wait.call_count, 1)
        self.assertEqual((target / "bin/tool").read_bytes(), b"test")

    def test_apk_endpoint_is_exact_and_local_files_are_excluded(self):
        apk = self.folder / "test.apk"
        endpoint = "http://example.org:8080"
        value = endpoint.encode()
        self.assertEqual(len(value), 23)
        record = struct.pack("<I",17) + b"online/server_url" + struct.pack("<III",32,4,23) + value + b"\x00"
        with zipfile.ZipFile(apk, "w") as package:
            package.writestr("assets/project.binary", record)
        with self.assertRaisesRegex(RuntimeError, "缺少"):
            self.build.verify_contents(apk, endpoint)
        with zipfile.ZipFile(apk, "a") as package:
            for abi, arch in self.build.ABIS.items():
                package.writestr(f"lib/{abi}/libgodot_android.so", b"")
                package.writestr(f"lib/{abi}/libmahjong_mcr.{arch}.so", b"")
        with self.assertRaisesRegex(RuntimeError, "中文断行数据"):
            self.build.verify_contents(apk, endpoint)
        with zipfile.ZipFile(apk, "a") as package:
            package.writestr("assets/icudt_godot.dat", b"icu")
        self.build.verify_contents(apk, endpoint)
        for wrong in ["http://example.org", "http://example.org:80", "http://example.org:8081"]:
            with self.assertRaisesRegex(RuntimeError, "联机地址"):
                self.build.verify_contents(apk, wrong)
        with zipfile.ZipFile(apk, "a") as package:
            package.writestr("assets/override.cfg", b"")
        with self.assertRaisesRegex(RuntimeError, "本机文件"):
            self.build.verify_contents(apk, endpoint)

    def test_missing_key_never_silently_replaces_existing_signature(self):
        with patch.object(self.build, "SIGNING", self.folder), patch.dict(os.environ, {}, clear=True):
            with self.assertRaisesRegex(RuntimeError, "备份"):
                self.build.signing_key(None)
            os.environ[self.build.KEY_ENV+"USER"] = "test"
            with self.assertRaisesRegex(RuntimeError, "同时设置"):
                self.build.signing_key(None)


if __name__ == "__main__":
    unittest.main()
