"""Build a separately installed, offline benchmark using the Android release template."""
import argparse
import io
from pathlib import Path
import shutil
import subprocess
import tempfile
import zipfile

from android_tools import BUILD_TOOLS, android_sdk, java_home, native_extensions
from build_android import android_template, package_lock, sign_and_verify, stage_android
from client_build import ROOT, godot_editor, run, run_godot


OUT = ROOT / "build/android-perf"
PACKAGE = "com.zhujian.mahjong.perf"
ENDPOINT = "http://127.0.0.1:8080"


def test_key(java):
    # A local disposable certificate. Never consult the release signing directory.
    key = OUT / "benchmark.p12"
    if not key.exists():
        run(
            java / "bin/keytool.exe",
            "-genkeypair",
            "-alias",
            "benchmark",
            "-keyalg",
            "RSA",
            "-validity",
            "3650",
            "-dname",
            "CN=Mahjong Benchmark",
            "-storetype",
            "PKCS12",
            "-keystore",
            key,
            "-storepass",
            "android",
            "-noprompt",
        )
    return key, "benchmark", "android"


def prepare(project):
    presets = project / "export_presets.cfg"
    text = presets.read_text(encoding="utf8")
    text = text.replace('package/unique_name="com.zhujian.mahjong"', f'package/unique_name="{PACKAGE}"')
    if f'package/unique_name="{PACKAGE}"' not in text:
        raise RuntimeError("无法隔离测试包名。")
    presets.write_text(text.replace('package/name="竹间麻将"', 'package/name="竹间性能测试"'), encoding="utf8")
    settings = project / "project.godot"
    text = settings.read_text(encoding="utf8").replace(
        'run/main_scene="res://menu.tscn"', 'run/main_scene="res://benchmark.tscn"'
    )
    settings.write_text(text, encoding="utf8")
    shutil.copyfile(ROOT / "tools/android_perf.gd", project / "benchmark.gd")
    (project / "benchmark.tscn").write_text(
        '[gd_scene load_steps=2 format=3]\n[ext_resource type="Script" path="res://benchmark.gd" id="1"]\n'
        '[node name="Benchmark" type="Node"]\nscript = ExtResource("1")\n',
        encoding="utf8",
    )


def baseline_ui(project, ref):
    """Change just the UI in the isolated tree, with no checkout or worktree edits."""
    commit = subprocess.check_output(
        ["git", "rev-parse", "--verify", "--end-of-options", ref + "^{commit}"], cwd=ROOT, text=True
    ).strip()
    archive = subprocess.check_output(["git", "archive", "--format=zip", commit, "client/ui"], cwd=ROOT)
    with zipfile.ZipFile(io.BytesIO(archive)) as source:
        paths = {"client/" + path.relative_to(project).as_posix(): path for path in (project / "ui").rglob("*.gd")}
        if paths.keys() != {name for name in source.namelist() if name.endswith(".gd")}:
            raise RuntimeError("基线与当前的 UI 脚本清单不同，请选用兼容的版本。")
        for name, path in paths.items():
            path.write_bytes(source.read(name))
    print(f"对照组 UI 版本 {commit}", flush=True)


def export_test(editor, template, java, sdk, extensions, ref):
    with tempfile.TemporaryDirectory(dir=OUT) as tmp:
        stage = Path(tmp)
        project, env = stage_android(stage, template, java, sdk, extensions, ENDPOINT, optimize_textures=ref is None)
        if ref is not None:
            baseline_ui(project, ref)
        prepare(project)
        run_godot(editor, project, "--import", env=env)
        unsigned = stage / "unsigned.apk"
        run_godot(editor, project, "--export-release", "Android", unsigned, env=env)
        apk = sign_and_verify(unsigned, java, sdk, ENDPOINT, signing=test_key(java))
        manifest = subprocess.check_output(
            [sdk / "build-tools" / BUILD_TOOLS / "aapt.exe", "dump", "badging", apk.name], cwd=stage
        )
        with zipfile.ZipFile(apk) as z:
            if f"package: name='{PACKAGE}'".encode() not in manifest or b"benchmark.tscn" not in z.read(
                "assets/project.binary"
            ):
                raise RuntimeError("测试包名或入口错误。")
            for film in (project / "assets/settlement").rglob("*.ogv"):
                if z.read("assets/" + film.relative_to(project).as_posix()) != film.read_bytes():
                    raise RuntimeError(f"测试包内的影片与原文件不一致，{film.name}")
        print(apk.replace(OUT / ("baseline.apk" if ref is not None else "benchmark.apk")))


def build(compare_with=None):
    OUT.mkdir(parents=True, exist_ok=True)
    with package_lock():
        editor, template = godot_editor(), android_template()
        java, sdk = java_home(), android_sdk()
        extensions = native_extensions(sdk)
        if compare_with:
            export_test(editor, template, java, sdk, extensions, compare_with)
        export_test(editor, template, java, sdk, extensions, None)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="生成独立的 Android 性能测试包")
    parser.add_argument("--compare-with", metavar="REV", help="额外生成对照包，使用指定版本的 UI 和原始纹理导入设置")
    args = parser.parse_args()
    try:
        build(args.compare_with)
    except (OSError, KeyError, RuntimeError, subprocess.SubprocessError, zipfile.BadZipFile) as error:
        raise SystemExit(f"性能包构建失败，{error}") from None
