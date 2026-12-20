"""Build a Linux x86_64 server archive with its headless runtime and native scorer."""
import os
from pathlib import Path
import platform
import subprocess
import tarfile
import tempfile

ROOT = Path(__file__).resolve().parents[1]


def build():
    if platform.system() != "Linux" or platform.machine() != "x86_64":
        raise SystemExit("请在 Linux x86_64 上运行")
    cache = Path(os.getenv("MAHJONG_BUILD", ROOT / "build/server"))
    runtime = cache / "runtime"
    godot = Path(os.getenv("GODOT", cache / "Godot_v4.7.2-stable_linux.x86_64"))
    subprocess.run(["bash", ROOT/"server/start.sh", "--prepare"],check=True)
    output = ROOT / "dist/linux-x86_64/mahjong-server.tar.gz"
    output.parent.mkdir(parents=True,exist_ok=True)
    with tempfile.TemporaryDirectory(dir=output.parent) as tmp:
        archive = Path(tmp)/output.name
        with tarfile.open(archive,"w:gz",compresslevel=5) as bundle:
            def add(path, name):
                bundle.add(path,arcname="mahjong-server/"+name)
            for name in ("start.sh","apk.sh","background.py","app.py","service.py","lobby.py","community.py","chat.py","engine.py","worker.gd","match.gd"):
                add(ROOT/"server"/name,name)
            add(godot,"runtime/godot")
            for name in ("project.godot","game","addons",".godot/extension_list.cfg"):
                add(runtime/name,"runtime/"+name)
            for file in (ROOT/"client/addons/mcr").glob("*LICENSE*"):
                add(file,"licenses/"+file.name)
            add(ROOT/"README.md","README.md")
            for release in sorted((ROOT/"docs"/"版本记录").glob("发布说明-*.md")):
                add(release, "docs/"+release.name)
            notice = Path(tmp)/"Godot.txt"
            notice.write_text("Godot Engine and third-party licenses: https://godotengine.org/license/\n")
            add(notice,"licenses/Godot.txt")
        archive.replace(output)
    print(output)


if __name__ == "__main__":
    build()
