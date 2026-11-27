"""Build the native scorer, export Godot, and publish one portable Windows x64 EXE."""
import hashlib
import ipaddress
import json
import msvcrt
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import zipfile
import zlib


ROOT = Path(__file__).resolve().parents[1]
CLIENT = ROOT / "client"
BUILD = ROOT / "build/windows"
TOOLS = BUILD / "tools"
OUTPUT = ROOT / "dist/windows-x64/竹间麻将.exe"
VERSION = "4.7.2"
RELEASE = f"https://github.com/godotengine/godot-builds/releases/download/{VERSION}-stable"
EDITOR = f"Godot_v{VERSION}-stable_win64"
TEMPLATE = "windows_release_x86_64.exe"


def run(*args, **kwargs):
    subprocess.run(args, check=True, **kwargs)


def sha256(path):
    with path.open("rb") as src:
        digest = hashlib.sha256()
        for data in iter(lambda: src.read(1024 * 1024), b""):
            digest.update(data)
    return digest.hexdigest()


def archive(url, filename, expected):
    path = TOOLS / filename
    if not path.exists() or sha256(path) != expected:
        part = path.with_suffix(".part")
        run("curl.exe", "--fail", "--location", "--retry", "2", "--output", part, url)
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


def godot_editor():
    for exe in [Path(os.environ["LOCALAPPDATA"]) / "Godot" / VERSION / (EDITOR + "_console.exe"),
                shutil.which("godot"), shutil.which("godot4")]:
        if exe and Path(exe).is_file():
            version = subprocess.check_output([exe, "--version"], text=True)
            if version.startswith(VERSION + ".stable"):
                return exe
    return unpack_tool(f"{RELEASE}/{EDITOR}.exe.zip", EDITOR + ".zip",
                       "731980f9608d61333e5baf54a2ef17210acc7a538446c0cb9969f002aca1e953",
                       EDITOR, EDITOR + "_console.exe")


def release_template():
    installed = Path(os.environ["APPDATA"]) / "Godot/export_templates" / (VERSION + ".stable") / TEMPLATE
    if installed.is_file():
        return installed
    cached = TOOLS / ("templates-" + VERSION) / TEMPLATE
    expected = "d34d36f3be1a6c49c56525ae86469b92e4f417ddf0b43cf00dd80c385c4b0562"
    if cached.is_file() and sha256(cached) == expected:
        return cached
    # Compressed ZIP member templates/windows_release_x86_64.exe in the pinned
    # official TPZ. Download its 38 MB range instead of all platforms (1.28 GB).
    part = TOOLS / "windows-template.deflate"
    url = f"https://godot-releases.nbg1.your-objectstorage.com/{VERSION}-stable/Godot_v{VERSION}-stable_export_templates.tpz"
    run("curl.exe", "--fail", "--location", "--retry", "2", "--range", "1243455810-1281346115",
        "--max-filesize", "37890306", "--output", part, url)
    data = zlib.decompress(part.read_bytes(), -zlib.MAX_WBITS)
    if hashlib.sha256(data).hexdigest() != expected:
        raise RuntimeError("Windows 导出模板校验失败")
    cached.parent.mkdir(parents=True, exist_ok=True)
    cached.write_bytes(data)
    part.unlink()
    return cached


def native_extension():
    cmake = shutil.which("cmake")
    programs = Path(os.environ["ProgramFiles"])
    if not cmake:
        bundled = sorted((programs / "Microsoft Visual Studio").glob(
            "*/*/Common7/IDE/CommonExtensions/Microsoft/CMake/CMake/bin/cmake.exe"), reverse=True)
        cmake = next((p for p in [programs / "CMake/bin/cmake.exe", *bundled] if p.is_file()), None)
    if not cmake:
        raise RuntimeError("请在编译机安装 CMake 或 Visual Studio 的 C++ CMake 工具。")
    qt = Path(os.environ["SystemDrive"] + "/Qt/Tools")
    compilers = [Path(p) for p in [shutil.which("g++"), *qt.glob("mingw*_64/bin/g++.exe")] if p]
    versions = {}
    for path in compilers:
        machine = subprocess.check_output([path, "-dumpmachine"], text=True)
        if machine.startswith("x86_64") and "mingw" in machine:
            version = subprocess.check_output([path, "-dumpfullversion"], text=True).strip()
            versions[path] = tuple(map(int, version.split(".")))
    compiler = max(versions, key=versions.get, default=None)
    target = BUILD / "native-bin"
    options = ["-DCMAKE_BUILD_TYPE=Release", "-DCMAKE_MSVC_RUNTIME_LIBRARY=MultiThreaded",
               "-DGODOTCPP_USE_STATIC_CPP=ON", f"-DPython3_EXECUTABLE={sys.executable}",
               f"-DMAHJONG_EXTENSION_DIR={target}"]
    if os.getenv("GODOT_CPP_SOURCE"):
        options.append("-DFETCHCONTENT_SOURCE_DIR_GODOTCPP=" + os.environ["GODOT_CPP_SOURCE"])
    if compiler:
        os.environ["PATH"] = str(compiler.parent) + os.pathsep + os.environ["PATH"]
        ninja = shutil.which("ninja") or Path(cmake).parent.parent.parent / "Ninja/ninja.exe"
        generator = "Ninja" if Path(ninja).is_file() else "MinGW Makefiles"
        options += ["-G", generator, f"-DCMAKE_CXX_COMPILER={compiler}"]
        if generator == "Ninja":
            options.append(f"-DCMAKE_MAKE_PROGRAM={ninja}")
        build_dir = BUILD / f"client-mcr-{generator.split()[0].lower()}-gcc{versions[compiler][0]}"
    else:
        options += ["-A", "x64"]
        build_dir = BUILD / "client-mcr-msvc"
    # Reconfiguring godot-cpp unconditionally regenerates the bindings and
    # recompiles them. CMake tracks source and CMakeLists changes on --build.
    settings = build_dir / "package-config.json"
    signature = json.dumps([str(cmake), *options, sha256(CLIENT / "native/profile.json")])
    if (not (build_dir / "CMakeCache.txt").exists() or not settings.is_file()
            or settings.read_text(encoding="utf-8") != signature):
        run(cmake, "-S", CLIENT / "native", "-B", build_dir, *options)
        settings.write_text(signature, encoding="utf-8")
    run(cmake, "--build", build_dir, "--config", "Release", "--target", "mahjong_mcr",
        "--parallel", str(min(os.cpu_count() or 2, 8)))
    return target / "mahjong_mcr.dll"


def nsis():
    return unpack_tool("https://downloads.sourceforge.net/project/nsis/NSIS%203/3.11/nsis-3.11.zip",
                       "nsis-3.11.zip", "c7d27f780ddb6cffb4730138cd1591e841f4b7edb155856901cdf5f214394fa1",
                       "nsis", "nsis-3.11/makensis.exe")


def parse_port(value):
    if not re.fullmatch(r"[0-9]{1,5}", value) or not 1 <= int(value) <= 65535:
        raise ValueError("请输入 1 到 65535 之间的端口号。")
    return int(value)


def parse_server_address(address):
    scheme, prefix, host = address.partition("://")
    if not prefix:
        scheme, host = "http", address
    host = host.removesuffix("/")
    if scheme.lower() not in ("http", "https") or "%" in host:
        raise ValueError("请输入有效的 HTTP 或 HTTPS 服务器地址。")
    port = None
    # In an IPv6 address only a colon after the closing bracket introduces a port.
    if host.count(":") == 1 or "]:" in host:
        host, value = host.rsplit(":", 1)
        port = parse_port(value)
    try:
        ip = (ipaddress.IPv6Address(host[1:-1]) if host.startswith("[") and host.endswith("]")
              else ipaddress.ip_address(host))
        host = f"[{ip}]" if ip.version == 6 else str(ip)
    except ValueError:
        labels = host.removesuffix(".").split(".")
        if (len(host) > 253 or labels[-1].isdigit()
                or not all(re.fullmatch(r"[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?", s) for s in labels)):
            raise ValueError("请输入有效的服务器 IP 或域名，可带端口。") from None
    return f"{scheme.lower()}://{host}", port


def prompt_server_url():
    while True:
        address = input("服务器地址（可含端口，例如 http://example.com:7999）[127.0.0.1]：").strip()
        try:
            base, port = parse_server_address(address or "127.0.0.1")
            break
        except ValueError as error:
            print(error)
    while port is None:
        try:
            port = parse_port(input("服务器端口 [8080]：").strip() or "8080")
        except ValueError as error:
            print(error)
    return f"{base}:{port}"


def export_game(stage, editor, template, extension, server_url):
    project = stage / "project"
    payload = stage / "payload"
    project.mkdir()
    payload.mkdir()
    for name in ["project.godot", "table.tscn", "menu.tscn", "online.tscn"]:
        shutil.copy2(CLIENT / name, project / name)
    with (project / "project.godot").open("a", encoding="utf-8") as settings:
        settings.write(f'\n[online]\nserver_url={json.dumps(server_url)}\n')
    for name in ["assets", "game", "ui"]:
        shutil.copytree(CLIENT / name, project / name)
    (project / "tests").mkdir()
    shutil.copy2(CLIENT / "tests/scoring_test.gd", project / "tests")
    addon = project / "addons/mcr"
    (addon / "bin").mkdir(parents=True)
    for src in (CLIENT / "addons/mcr").glob("mcr.gdextension*"):
        shutil.copy2(src, addon)
    shutil.copy2(extension, addon / "bin")
    preset = (CLIENT / "export_presets.cfg").read_text(encoding="utf-8")
    (project / "export_presets.cfg").write_text(
        preset + f'\ncustom_template/release="{template.as_posix()}"\n', encoding="utf-8")
    run(editor, "--headless", "--path", project, "--import")
    run(editor, "--headless", "--path", project, "--script", "res://tests/scoring_test.gd", timeout=60)
    run(editor, "--headless", "--path", project, "--export-release", "Windows Desktop", payload / "Mahjong.exe")
    if not (payload / "Mahjong.exe").is_file() or not list(payload.rglob(extension.name)):
        raise RuntimeError("导出缺少游戏主程序或算番 DLL。")
    notices = payload / "licenses"
    notices.mkdir()
    (notices / "Godot.txt").write_text("Godot Engine and third-party licenses: https://godotengine.org/license/\n",
                                      encoding="utf-8")
    for name in ["addons/mcr/MAHJONG-LICENSE.txt", "addons/mcr/GODOT-CPP-LICENSE.md", "assets/tiles/LICENSE.md"]:
        shutil.copy2(CLIENT / name, notices)
    return payload


def build():
    server_url = prompt_server_url()
    print(f"客户端联机地址：{server_url}", flush=True)
    TOOLS.mkdir(parents=True, exist_ok=True)
    (ROOT / "build/.gdignore").touch()
    with (BUILD / "package.lock").open("a+b") as lock:
        lock.seek(0)
        try:
            msvcrt.locking(lock.fileno(), msvcrt.LK_NBLCK, 1)
        except OSError:
            raise RuntimeError("已有打包任务正在运行。") from None
        print("[1/4] 编译 Windows x64 算番扩展", flush=True)
        extension = native_extension()
        print("[2/4] 准备导出工具和运行时", flush=True)
        editor, template, packer = godot_editor(), release_template(), nsis()
        with tempfile.TemporaryDirectory(prefix="package-", dir=BUILD) as tmp:
            stage = Path(tmp)
            print("[3/4] 导出游戏并封装单文件", flush=True)
            payload = export_game(stage, editor, template, extension, server_url)
            portable = stage / OUTPUT.name
            run(packer, "/V2", "/INPUTCHARSET", "UTF8", f"/DPAYLOAD={payload}",
                f"/DPACKAGE={portable}", ROOT / "packaging/portable.nsi")
            print("[4/4] 从空目录启动成品验证", flush=True)
            clean = stage / "standalone"
            clean.mkdir()
            portable = portable.replace(clean / OUTPUT.name)
            log = stage / "smoke.log"
            env = {**os.environ, "PATH": str(Path(os.environ["SystemRoot"]) / "System32")}
            run(portable, "--headless", "--log-file", log, "--fixed-fps", "5", "--quit-after", "20",
                cwd=clean, env=env, timeout=90)
            report = log.read_text(encoding="utf-8", errors="replace")
            if "Godot Engine" not in report or "ERROR:" in report:
                raise RuntimeError("成品启动验证失败：\n" + report)
            OUTPUT.parent.mkdir(parents=True, exist_ok=True)
            portable.replace(OUTPUT)
    print(f"\n打包完成：{OUTPUT}", flush=True)


if __name__ == "__main__":
    try:
        build()
    except (EOFError, KeyboardInterrupt):
        sys.exit("\n已取消打包。")
    except (OSError, RuntimeError, subprocess.SubprocessError, zlib.error, zipfile.BadZipFile) as error:
        sys.exit(f"\n打包失败：{error}")
