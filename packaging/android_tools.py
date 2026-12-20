"""Pinned Windows tools for the Android APK. No system-wide SDK or PATH changes."""
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import time

from client_build import CLIENT, ROOT, archive, native_sources, run, sha256


BUILD = ROOT / "build/android"
TOOLS = BUILD / "tools"
GOOGLE = "https://dl.google.com/android/repository/"
NDK = "29.0.14206865"
BUILD_TOOLS = "36.1.0"
ABIS = {"arm64-v8a": "arm64", "armeabi-v7a": "arm32", "x86_64": "x86_64"}


def mobile_textures(project):
    """Apply mobile import settings to the disposable Android export tree only."""
    ink = project / "assets/ink"
    # At 2x scale the title is 986 px wide and each call uses half its sheet.
    # Keep original sizes for the full-screen backgrounds and tile face atlas.
    for name, limit in (("calls", 768), ("title", 1296), ("brush", 1296)):
        path = ink / f"{name}.png.import"
        text = path.read_text(encoding="utf8")
        path.write_text(text.replace("process/size_limit=0", f"process/size_limit={limit}"), encoding="utf8")
    # Keep the original RGB grids and mipmaps. The GLES 3 preset exports ETC2.
    images = list(ink.glob("cards[0-9]*.webp.import"))
    images.extend((project / "assets/characters").glob("*.webp.import"))
    images.extend(project / f"assets/settlement/{name}.webp.import"
                  for name in ("winds", "ink", "stars", "moon", "jade"))
    for path in images:
        text = path.read_text(encoding="utf8")
        path.write_text(text.replace("compress/mode=0", "compress/mode=2"), encoding="utf8")


def install(target, check, filename, digest, folder="", base=GOOGLE):
    if (target / check).is_file():
        return target
    if target.exists():
        raise RuntimeError(f"工具目录不完整，请检查 {target} 中的 {check}。")
    print(f"准备 {filename}", flush=True)
    target.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=BUILD) as tmp, archive(base + filename, filename, digest, TOOLS) as package:
        tree = Path(tmp) / "src"
        package.extractall(tree)
        if not (tree / folder / check).is_file():
            raise RuntimeError(f"{filename} 中缺少 {check}")
        # Windows can briefly keep files in a freshly extracted NDK open.
        # Keep the cache atomic even when a scanner delays the directory rename.
        for attempt in range(6):
            try:
                (tree / folder).rename(target)
                break
            except PermissionError:
                if attempt == 5 or target.exists():
                    raise
                time.sleep(0.25 * 2**attempt)
    return target


def java_home():
    if os.getenv("JAVA_HOME"):
        home = Path(os.environ["JAVA_HOME"])
        release = home / "release"
        metadata = release.read_text(encoding="utf-8") if release.is_file() else ""
        version = re.search(r'^JAVA_VERSION="(\d+)', metadata, re.MULTILINE)
        if (version and int(version.group(1)) >= 17
                and all((home / f"bin/{name}.exe").is_file() for name in ("java", "javac", "keytool"))):
            return home
    return install(TOOLS / "jdk17", "bin/java.exe", "amazon-corretto-17.0.21.1.2-windows-x64-jdk.zip",
                   "2c8f079d861a42574718085186dccd0a15376dd6922f6abd395b4be436d780c2", "jdk17.0.21_1",
                   "https://corretto.aws/downloads/resources/17.0.21.1.2/")


def android_sdk():
    for path in [os.getenv("ANDROID_HOME"), os.getenv("ANDROID_SDK_ROOT"),
                 Path(os.environ["LOCALAPPDATA"]) / "Android/Sdk"]:
        if path and (Path(path) / "platform-tools/adb.exe").is_file() and all(
                (Path(path) / "build-tools" / BUILD_TOOLS / name).is_file()
                for name in ("lib/apksigner.jar", "zipalign.exe", "aapt.exe")):
            return Path(path)
    sdk = BUILD / "sdk"
    install(sdk / "platform-tools", "adb.exe", "platform-tools_r37.0.3-win.zip",
            "89d108360a3bf2924d3bea837239edaccc22fd6ff5befd3787c4348a9fe4f09d", "platform-tools")
    install(sdk / "build-tools" / BUILD_TOOLS, "lib/apksigner.jar", "build-tools_r36.1_windows.zip",
            "23189d2d52b40a070a05e9cf7e497c9563f67fee76902e8fd3135ef29ef4dbeb", "android-16")
    return sdk


def native_extensions(sdk):
    ndk = sdk / "ndk" / NDK
    if not (ndk / "build/cmake/android.toolchain.cmake").is_file():
        ndk = install(TOOLS / "ndk-r29", "build/cmake/android.toolchain.cmake", "android-ndk-r29-windows.zip",
                      "4f83a1a87ea0d33ae2b43812ce27b768be949bc78acf90b955134d19e3068f1c", "android-ndk-r29")
    cmake = sdk / "cmake/3.22.1"
    if not (cmake / "bin/ninja.exe").is_file():
        cmake = install(TOOLS / "cmake", "bin/ninja.exe", "cmake-3.22.1-windows.zip",
                        "c9a9d568452a20cf27d703cb21ef9529dd67bda6be048c4d4b884acb3ac3a2b8")
    bindings, sqlite = native_sources()
    return [compile_abi(cmake / "bin", ndk, bindings, sqlite, abi, arch) for abi, arch in ABIS.items()]


def compile_abi(bin_dir, ndk, bindings, sqlite, abi, arch):
    print(f"编译算番库 {abi}", flush=True)
    directory = BUILD / arch
    output = BUILD / "bin"
    cmake = bin_dir / "cmake.exe"
    options = ["-G", "Ninja", "-DCMAKE_BUILD_TYPE=Release", f"-DCMAKE_MAKE_PROGRAM={bin_dir / 'ninja.exe'}",
               f"-DCMAKE_TOOLCHAIN_FILE={ndk / 'build/cmake/android.toolchain.cmake'}",
               f"-DANDROID_ABI={abi}", "-DANDROID_PLATFORM=android-24", "-DANDROID_STL=c++_static",
               f"-DPython3_EXECUTABLE={sys.executable}", f"-DFETCHCONTENT_SOURCE_DIR_GODOTCPP={bindings}",
               f"-DFETCHCONTENT_SOURCE_DIR_SQLITE={sqlite}",
               f"-DMAHJONG_EXTENSION_DIR={output}"]
    signature = json.dumps([str(cmake), *options, sha256(CLIENT / "native/profile.json")])
    config = directory / "package-config.json"
    if (not (directory / "build.ninja").exists() or not config.is_file()
            or config.read_text(encoding="utf-8") != signature):
        run(cmake, "-S", CLIENT / "native", "-B", directory, *options)
        config.write_text(signature, encoding="utf-8")
    run(cmake, "--build", directory, "--target", "mahjong_mcr", "--parallel", str(min(os.cpu_count() or 2, 8)))
    extension = output / f"libmahjong_mcr.{arch}.so"
    readelf = ndk / "toolchains/llvm/prebuilt/windows-x86_64/bin/llvm-readelf.exe"
    symbols = subprocess.check_output([readelf, "--dyn-syms", "--wide", extension], text=True)
    if "mahjong_mcr_init" not in symbols:
        raise RuntimeError(f"{abi} 算番库缺少 GDExtension 入口。")
    return extension
