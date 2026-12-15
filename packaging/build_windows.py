"""Build the native scorer, export Godot, and publish one portable Windows x64 EXE."""
import json
import msvcrt
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import time
import zipfile
import zlib

from client_build import (
    CLIENT, ROOT, TOOLS, check_project, copy_licenses, godot_editor, native_sources, release_template, run, run_godot,
    server_url, sha256, stage_project, unpack_tool, write_presets,
)


BUILD = ROOT / "build/windows"
OUTPUT = ROOT / "dist/windows-x64/竹间麻将.exe"
TEMPLATE = "windows_release_x86_64.exe"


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
    bindings, sqlite = native_sources()
    options = ["-DCMAKE_BUILD_TYPE=Release", "-DCMAKE_MSVC_RUNTIME_LIBRARY=MultiThreaded",
               "-DGODOTCPP_USE_STATIC_CPP=ON", f"-DPython3_EXECUTABLE={sys.executable}",
               f"-DFETCHCONTENT_SOURCE_DIR_GODOTCPP={bindings}", f"-DFETCHCONTENT_SOURCE_DIR_SQLITE={sqlite}",
               f"-DMAHJONG_EXTENSION_DIR={target}"]
    if compiler:
        os.environ["PATH"] = str(compiler.parent) + os.pathsep + os.environ["PATH"]
        ninja = shutil.which("ninja") or Path(cmake).parent.parent.parent / "Ninja/ninja.exe"
        generator = "Ninja" if Path(ninja).is_file() else "MinGW Makefiles"
        options += ["-G", generator, f"-DCMAKE_CXX_COMPILER={compiler}",
                    f"-DCMAKE_C_COMPILER={compiler.with_name('gcc.exe')}"]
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


def export_game(stage, editor, template, extension, endpoint):
    project = stage / "project"
    payload = stage / "payload"
    stage_project(project, endpoint, [extension])
    payload.mkdir()
    write_presets(project, 0, template)
    check_project(editor, project)
    run_godot(editor, project, "--export-release", "Windows Desktop", payload / "Mahjong.exe")
    if not (payload / "Mahjong.exe").is_file() or not list(payload.rglob(extension.name)):
        raise RuntimeError("导出缺少游戏主程序或算番 DLL。")
    copy_licenses(payload)
    return payload


def replace_exe(source, destination):
    # Windows can keep a newly written or just-exited executable open briefly.
    for attempt in range(6):
        try:
            return source.replace(destination)
        except PermissionError:
            if attempt == 5:
                raise
            time.sleep(0.2 * 2**attempt)


def build():
    endpoint = server_url()
    print(f"客户端联机地址：{endpoint}", flush=True)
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
        editor, packer = godot_editor(), nsis()
        template = release_template(TEMPLATE, TOOLS, 1243455810, 37890306,
                                    "d34d36f3be1a6c49c56525ae86469b92e4f417ddf0b43cf00dd80c385c4b0562")
        with tempfile.TemporaryDirectory(prefix="package-", dir=BUILD) as tmp:
            stage = Path(tmp)
            print("[3/4] 导出游戏并封装单文件", flush=True)
            payload = export_game(stage, editor, template, extension, endpoint)
            portable = stage / OUTPUT.name
            run(packer, "/V2", "/INPUTCHARSET", "UTF8", f"/DPAYLOAD={payload}",
                f"/DPACKAGE={portable}", ROOT / "packaging/portable.nsi")
            print("[4/4] 从空目录启动成品验证", flush=True)
            clean = stage / "standalone"
            clean.mkdir()
            portable = replace_exe(portable, clean / OUTPUT.name)
            log = stage / "smoke.log"
            env = {**os.environ, "PATH": str(Path(os.environ["SystemRoot"]) / "System32")}
            run(portable, "--headless", "--log-file", log, "--fixed-fps", "5", "--quit-after", "20",
                cwd=clean, env=env, timeout=90)
            report = log.read_text(encoding="utf-8", errors="replace")
            if "Godot Engine" not in report or "ERROR:" in report:
                raise RuntimeError("成品启动验证失败：\n" + report)
            OUTPUT.parent.mkdir(parents=True, exist_ok=True)
            replace_exe(portable, OUTPUT)
    print(f"\n打包完成：{OUTPUT}", flush=True)


if __name__ == "__main__":
    try:
        build()
    except (EOFError, KeyboardInterrupt):
        sys.exit("\n已取消打包。")
    except (OSError, RuntimeError, subprocess.SubprocessError, zlib.error, zipfile.BadZipFile) as error:
        sys.exit(f"\n打包失败：{error}")
