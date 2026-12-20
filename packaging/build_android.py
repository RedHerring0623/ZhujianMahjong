"""Export and verify a signed universal APK from Windows."""
from contextlib import contextmanager
import json
import os
from pathlib import Path
import secrets
import struct
import subprocess
import sys
import tempfile
import zipfile
import zlib

from android_tools import ABIS, BUILD, BUILD_TOOLS, TOOLS, android_sdk, java_home, mobile_textures, native_extensions
from client_build import (
    CLIENT, ROOT, VERSION, check_project, copy_licenses, godot_editor, release_template, run, run_godot, server_url,
    stage_project, write_presets,
)


OUTPUT = ROOT / "dist/android/竹间麻将.apk"
SIGNING = ROOT / ".android-signing"
KEY_ENV = "GODOT_ANDROID_KEYSTORE_RELEASE_"


def signing_key(java):
    path, alias, password = (os.getenv(KEY_ENV + key) for key in ("PATH", "USER", "PASSWORD"))
    if path or alias or password:
        if not (path and alias and password and Path(path).is_file()):
            raise RuntimeError(f"指定签名时请同时设置 {KEY_ENV}PATH、USER 和 PASSWORD，并确认密钥库文件存在。")
        return Path(path), alias, password
    key = SIGNING / "mahjong.p12"
    secret = SIGNING / "password.txt"
    alias = "mahjong"
    if not SIGNING.exists():
        print("首次构建生成本地签名，请妥善备份 .android-signing 目录以便覆盖更新。", flush=True)
        password = secrets.token_urlsafe(32)
        with tempfile.TemporaryDirectory(dir=BUILD) as tmp:
            folder = Path(tmp) / "key"
            folder.mkdir()
            run(java / "bin/keytool.exe", "-genkeypair", "-alias", alias, "-keyalg", "RSA", "-keysize", "3072",
                "-validity", "10000", "-dname", "CN=Zhujian Mahjong", "-storetype", "PKCS12",
                "-keystore", folder / key.name, "-storepass:env", "APK_PASSWORD", "-noprompt",
                env={**os.environ, "APK_PASSWORD": password})
            (folder / secret.name).write_text(password, encoding="ascii")
            folder.rename(SIGNING)
    if not key.is_file() or not secret.is_file() or not secret.read_text(encoding="ascii").strip():
        raise RuntimeError(".android-signing 中缺少密钥或密码。请从备份恢复原签名。")
    return key, alias, secret.read_text(encoding="ascii").strip()


def android_template():
    return release_template("android_release.apk", TOOLS, 125835048, 103949600,
                            "6d1bb2cfa126a1b1c87e064a35b3cbd181bef0ec784dec1efd1d64dffa8be6cb")


def stage_android(stage, template, java, sdk, extensions, endpoint, *, optimize_textures=True):
    project = stage / "project"
    # Godot parses scripts with the Windows scorer, then packs only the matching Android libraries.
    stage_project(project, endpoint, [CLIENT / "addons/mcr/bin/mahjong_mcr.dll", *extensions])
    if optimize_textures:
        mobile_textures(project)
    write_presets(project, 1, template)
    copy_licenses(project)
    # Keep SDK paths and generated editor settings out of the developer's Godot profile.
    profile = stage / "profile"
    settings = profile / "Godot"
    settings.mkdir(parents=True)
    version = VERSION.rsplit(".", 1)[0]
    (settings / f"editor_settings-{version}.tres").write_text(
        '[gd_resource type="EditorSettings" format=3]\n\n[resource]\n'
        # The benchmark may use an existing wireless or emulator connection.
        'export/android/shutdown_adb_on_exit = false\n'
        f'export/android/java_sdk_path = {json.dumps(java.as_posix(), ensure_ascii=False)}\n'
        f'export/android/android_sdk_path = {json.dumps(sdk.as_posix(), ensure_ascii=False)}\n', encoding="utf-8")
    env = {**os.environ, "APPDATA": str(profile), "LOCALAPPDATA": str(profile),
           "JAVA_HOME": str(java), "ANDROID_HOME": str(sdk), "ANDROID_SDK_ROOT": str(sdk)}
    return project, env


def export_game(stage, editor, template, java, sdk, extensions, endpoint):
    project, env = stage_android(stage, template, java, sdk, extensions, endpoint)
    check_project(editor, project, env, phone=True)
    unsigned = stage / "unsigned.apk"
    run_godot(editor, project, "--export-release", "Android", unsigned, env=env)
    return unsigned


def verify_contents(apk, endpoint):
    with zipfile.ZipFile(apk) as package:
        files = set(package.namelist())
        for abi, arch in ABIS.items():
            for library in ("libgodot_android.so", f"libmahjong_mcr.{arch}.so"):
                if f"lib/{abi}/{library}" not in files:
                    raise RuntimeError(f"APK 缺少 {abi} 的 {library}")
        # The editor has built-in ICU data even when the exported game lacks it.
        if "assets/icudt_godot.dat" not in files or not package.getinfo("assets/icudt_godot.dat").file_size:
            raise RuntimeError("APK 缺少中文断行数据，请检查 internationalization/locale/include_text_server_data。")
        if any(p.lower().endswith((".dll", ".jks", ".keystore", ".p12", "password.txt", "override.cfg"))
               or p.startswith("assets/tests/") for p in files):
            raise RuntimeError("APK 含有不应发布的本机文件。")
        # Godot 4.7 encodes the key, then a length-prefixed STRING Variant with
        # four-byte padding. A plain substring also accepts a different port or host.
        address = endpoint.encode("utf-8")
        key = b"online/server_url"
        setting = (struct.pack("<I", len(key)) + key
                   + struct.pack("<III", 8 + (len(address) + 3) // 4 * 4, 4, len(address)) + address)
        if "assets/project.binary" not in files or setting not in package.read("assets/project.binary"):
            raise RuntimeError("APK 联机地址与 client/override.cfg 不一致。")


def sign_and_verify(unsigned, java, sdk, endpoint, *, signing=None):
    tools = sdk / "build-tools" / BUILD_TOOLS
    aligned = unsigned.with_name("aligned.apk")
    signed = unsigned.with_name("signed.apk")
    key, alias, password = signing if signing is not None else signing_key(java)
    signer = [java / "bin/java.exe", "-jar", tools / "lib/apksigner.jar"]
    # Windows aapt and zipalign can misread non-ASCII paths. Pass only the
    # short temporary filenames and let Windows set the working directory.
    run(tools / "zipalign.exe", "-P", "16", "-f", "4", unsigned.name, aligned.name, cwd=unsigned.parent)
    run(*signer, "sign", "--ks", key, "--ks-key-alias", alias, "--ks-pass", "env:APK_PASSWORD",
        "--key-pass", "env:APK_PASSWORD", "--out", signed, aligned, env={**os.environ, "APK_PASSWORD": password})
    run(*signer, "verify", "--verbose", "--print-certs", signed)
    run(tools / "zipalign.exe", "-c", "-P", "16", "4", signed.name, cwd=unsigned.parent)
    manifest = subprocess.check_output([tools / "aapt.exe", "dump", "badging", signed.name], cwd=unsigned.parent)
    if b"android.permission.INTERNET" not in manifest or b"application-debuggable" in manifest:
        raise RuntimeError("APK 缺少联网权限或未关闭调试。")
    verify_contents(signed, endpoint)
    return signed


@contextmanager
def package_lock():
    import msvcrt

    TOOLS.mkdir(parents=True, exist_ok=True)
    (ROOT / "build/.gdignore").touch()
    with (BUILD / "package.lock").open("a+b") as lock:
        lock.seek(0)
        try:
            msvcrt.locking(lock.fileno(), msvcrt.LK_NBLCK, 1)
        except OSError:
            raise RuntimeError("已有 APK 打包任务正在运行。") from None
        yield


def build():
    endpoint = server_url()
    print(f"客户端联机地址：{endpoint}", flush=True)
    with package_lock():
        print("[1/4] 准备 Godot 和 Android 工具", flush=True)
        editor = godot_editor()
        java, sdk = java_home(), android_sdk()
        template = android_template()
        print("[2/4] 编译 Android 原生算番扩展", flush=True)
        extensions = native_extensions(sdk)
        with tempfile.TemporaryDirectory(prefix="apk-", dir=BUILD) as tmp:
            print("[3/4] 导出 Android 发布包", flush=True)
            unsigned = export_game(Path(tmp), editor, template, java, sdk, extensions, endpoint)
            print("[4/4] 对齐、签名并验证 APK", flush=True)
            signed = sign_and_verify(unsigned, java, sdk, endpoint)
            OUTPUT.parent.mkdir(parents=True, exist_ok=True)
            signed.replace(OUTPUT)
    print(f"\n打包完成：{OUTPUT}", flush=True)


if __name__ == "__main__":
    try:
        build()
    except KeyboardInterrupt:
        sys.exit("\n已取消打包。")
    except (OSError, RuntimeError, subprocess.SubprocessError, zlib.error, zipfile.BadZipFile) as error:
        sys.exit(f"\n打包失败：{error}")
