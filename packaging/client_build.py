"""Shared inputs for Windows and Android client exports on Windows."""
import configparser
import hashlib
import ipaddress
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
from urllib.parse import urlsplit
from urllib.request import urlopen
import zipfile
import zlib


ROOT = Path(__file__).resolve().parents[1]
CLIENT = ROOT / "client"
CONFIG = CLIENT / "override.cfg"
TOOLS = ROOT / "build/windows/tools"
VERSION = "4.7.2"
RELEASE = f"https://github.com/godotengine/godot-builds/releases/download/{VERSION}-stable"
EDITOR = f"Godot_v{VERSION}-stable_win64"
CLIENT_CHECKS = {
    "augment_registry_test.gd": "Official augment registry, art and hook checks: 0 failures.",
    "scoring_test.gd": "Verified positive scoring coverage 81/81; failures 0.",
    "bot_routes_test.gd": "0 failures. Exhaustive / compact us",
    "fan_book_test.gd": "81 scored examples, section, search and JSON overlay tests: 0 failures.",
    "augment_match_test.gd": "Five-hand matches: 45 hands,",
    "local_store_test.gd": "Local SQLite: 0 failures.",
    "local_hex_test.gd": "Offline five-hand matches: 0 failures.",
    "local_room_test.gd": "Offline room UI: 0 failures.",
    "local_history_test.gd": "Menu and local history: 0 failures.",
    "character_voice_test.gd": "Character voice: 0 failures.",
    "voice_gallery_test.gd": "Voice gallery: 320 exact takes, 0 failures.",
    "teahouse_layout_test.gd": "Teahouse layouts: 0 failures.",
}


def run(*args, **kwargs):
    subprocess.run(args, check=True, **kwargs)


def run_godot(editor, project, *args, env=None, timeout=None, expect=None):
    """Godot can exit with status 0 after a script failed to compile or stopped early."""
    step = args[1] if args[0] == "--script" else args[0]
    print(f"Godot 正在运行 {step}", flush=True)
    result = subprocess.run([editor, "--headless", "--path", project, *args], env=env, timeout=timeout,
                            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, encoding="utf-8", errors="replace")
    output = re.sub(r"\x1b\[[0-9;]*m", "", result.stdout)
    print(output, end="", flush=True)
    if result.returncode or "ERROR:" in output or (expect and expect not in output):
        raise RuntimeError(f"Godot 验证失败（{step}），请检查上方日志。")


def check_project(editor, project, env=None, *, phone=False):
    run_godot(editor, project, "--import", env=env)
    for script, success in CLIENT_CHECKS.items():
        run_godot(editor, project, "--script", f"res://tests/{script}", env=env, timeout=90, expect=success)
    if phone:
        run_godot(editor, project, "--script", "res://tests/phone_test.gd", env=env, timeout=120,
                  expect="Phone UI: 0 failures.")


def sha256(path):
    with path.open("rb") as src:
        digest = hashlib.sha256()
        for data in iter(lambda: src.read(1024 * 1024), b""):
            digest.update(data)
    return digest.hexdigest()


def archive(url, filename, expected, tools=TOOLS):
    path = tools / filename
    if not path.exists() or sha256(path) != expected:
        print(f"正在下载 {filename}", flush=True)
        part = path.with_suffix(".part")
        try:
            run("curl.exe", "--fail", "--location", "--retry", "2", "--connect-timeout", "30",
                "--speed-limit", "4096", "--speed-time", "90", "--output", part, url)
        except subprocess.CalledProcessError as exc:
            # Schannel can fail during its online revocation check. Retry with
            # Python's default HTTPS verification and the same pinned hash.
            if exc.returncode != 35 or not url.startswith("https://"):
                raise
            print(f"使用 Python HTTPS 重试下载 {filename}", flush=True)
            with urlopen(url, timeout=90) as response, part.open("wb") as out:
                shutil.copyfileobj(response, out, 1024 * 1024)
        if sha256(part) != expected:
            raise RuntimeError(f"下载文件校验失败：{filename}")
        part.replace(path)
    return zipfile.ZipFile(path)


def unpack_tool(url, filename, digest, directory, exe):
    target = TOOLS / directory
    if not (target / exe).is_file():
        with tempfile.TemporaryDirectory(dir=TOOLS) as tmp, archive(url, filename, digest) as zipped:
            staging = Path(tmp) / "unpacked"
            zipped.extractall(staging)
            if not (staging / exe).is_file():
                raise RuntimeError(f"工具压缩包中缺少 {exe}")
            staging.rename(target)
    return target / exe


def native_sources():
    """Use the same pinned source trees for Windows and all Android ABIs."""
    bindings = os.getenv("GODOT_CPP_SOURCE")
    if not bindings:
        commit = "714c9e2c165db2dcb7e6ea57e62a04204d3cfbfa"
        bindings = unpack_tool(f"https://codeload.github.com/godotengine/godot-cpp/zip/{commit}",
                               "godot-cpp-check.zip", "6faf8f6318d16368a964c457f529ca40b052eed2c0e11efe53d095c1c74e79e1",
                               "godot-cpp", f"godot-cpp-{commit}/CMakeLists.txt").parent
    sqlite = unpack_tool("https://sqlite.org/2026/sqlite-amalgamation-3550000.zip",
                         "sqlite-amalgamation-3550000.zip",
                         "c3408626159420e3096ff78825648787eb92e3e1250ecbae1ea096cfeb1fd782",
                         "sqlite-3550000", "sqlite-amalgamation-3550000/sqlite3.c").parent
    return bindings, sqlite


def godot_editor():
    TOOLS.mkdir(parents=True, exist_ok=True)
    for exe in [os.getenv("GODOT"), Path(os.environ["LOCALAPPDATA"]) / "Godot" / VERSION / (EDITOR + "_console.exe"),
                shutil.which("godot"), shutil.which("godot4")]:
        if exe and Path(exe).is_file():
            version = subprocess.check_output([exe, "--version"], text=True)
            if version.startswith(VERSION + ".stable"):
                return exe
    return unpack_tool(f"{RELEASE}/{EDITOR}.exe.zip", EDITOR + ".zip",
                       "731980f9608d61333e5baf54a2ef17210acc7a538446c0cb9969f002aca1e953",
                       EDITOR, EDITOR + "_console.exe")


def release_template(name, tools, offset, length, expected):
    installed = Path(os.environ["APPDATA"]) / "Godot/export_templates" / (VERSION + ".stable") / name
    if installed.is_file():
        return installed
    cached = tools / ("templates-" + VERSION) / name
    if cached.is_file() and sha256(cached) == expected:
        return cached
    # Download only this deflated member from the official 1.28 GB export archive.
    part = tools / (name + ".deflate")
    url = f"https://godot-releases.nbg1.your-objectstorage.com/{VERSION}-stable/Godot_v{VERSION}-stable_export_templates.tpz"
    run("curl.exe", "--fail", "--location", "--retry", "2", "--range", f"{offset}-{offset + length - 1}",
        "--max-filesize", str(length), "--output", part, url)
    data = zlib.decompress(part.read_bytes(), -zlib.MAX_WBITS)
    if hashlib.sha256(data).hexdigest() != expected:
        raise RuntimeError(f"导出模板校验失败：{name}")
    cached.parent.mkdir(parents=True, exist_ok=True)
    cached.write_bytes(data)
    part.unlink()
    return cached


def write_presets(project, index, template):
    preset = (CLIENT / "export_presets.cfg").read_text(encoding="utf-8")
    section = f"[preset.{index}.options]"
    if preset.count(section) != 1:
        raise RuntimeError(f"导出配置中缺少唯一的 {section}")
    preset = preset.replace(section, section + f'\ncustom_template/release="{template.as_posix()}"')
    (project / "export_presets.cfg").write_text(preset, encoding="utf-8")


def server_url(path=CONFIG):
    """Read only the setting Godot uses in a local game. Never ship the whole override."""
    if not path.is_file():
        raise RuntimeError(f"缺少 {path}，请复制 client/override.example.cfg 为 override.cfg 并设置联机地址。")
    config = configparser.ConfigParser(interpolation=None, inline_comment_prefixes=(";", "#"))
    config.optionxform = str
    try:
        config.read_string(path.read_text(encoding="utf-8-sig"))
        if "server_url" in config.defaults():
            raise ValueError
        value = json.loads(config["online"]["server_url"])
        if not isinstance(value, str):
            raise ValueError
        value = value.strip().removesuffix("/")
        url = urlsplit(value)
        host = url.hostname
        if (not host or url.scheme not in ("http", "https") or url.path
                or any(c in value for c in "@?#%") or value.endswith(":")
                or any(c.isspace() or ord(c) < 32 for c in value) or url.port == 0):
            raise ValueError
        try:
            ipaddress.ip_address(host)
        except ValueError:
            labels = host.removesuffix(".").split(".")
            if (len(host) > 253 or labels[-1].isdigit() or not all(
                    re.fullmatch(r"[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?", label) for label in labels)):
                raise ValueError from None
    except (ValueError, KeyError, configparser.Error):
        raise RuntimeError(f'{path} 的 [online] 需要有效地址，例如 server_url="https://example.com:7999"。') from None
    if host == "localhost" or host == "::1" or host.startswith("127."):
        print("提示：当前地址指向设备本机。在手机或其他电脑上联机请改用可访问的服务器地址。")
    return value


def stage_project(project, endpoint, extensions):
    project.mkdir()
    for name in ["project.godot", "table.tscn", "menu.tscn", "local_room.tscn", "online.tscn"]:
        shutil.copy2(CLIENT / name, project / name)
    with (project / "project.godot").open("a", encoding="utf-8") as settings:
        settings.write(f'\n[online]\nserver_url={json.dumps(endpoint)}\n')
    for name in ["assets", "game", "ui"]:
        shutil.copytree(CLIENT / name, project / name)
    (project / "tests").mkdir()
    for script in [*CLIENT_CHECKS, "phone_test.gd"]:
        shutil.copy2(CLIENT / "tests" / script, project / "tests")
    addon = project / "addons/mcr"
    (addon / "bin").mkdir(parents=True)
    for src in (CLIENT / "addons/mcr").glob("mcr.gdextension*"):
        shutil.copy2(src, addon)
    for extension in extensions:
        shutil.copy2(extension, addon / "bin")


def copy_licenses(folder):
    notices = folder / "licenses"
    notices.mkdir()
    (notices / "Godot.txt").write_text("Godot Engine and third-party licenses: https://godotengine.org/license/\n",
                                      encoding="utf-8")
    for name in ["addons/mcr/MAHJONG-LICENSE.txt", "addons/mcr/GODOT-CPP-LICENSE.md", "assets/tiles/LICENSE.md"]:
        shutil.copy2(CLIENT / name, notices)
