"""Run the shared Mahjong server in the Windows launcher console."""
import argparse
import msvcrt
import os
from pathlib import Path
import socket
import subprocess
import sys
import zipfile

import app
from engine import PROJECT
from service import DATA

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "packaging"))
from client_build import godot_editor


class WindowsServer(app.ThreadingHTTPServer):
    # A wildcard bind must not share a port with another app on 127.0.0.1.
    allow_reuse_address = False

    def server_bind(self):
        self.socket.setsockopt(socket.SOL_SOCKET, socket.SO_EXCLUSIVEADDRUSE, 1)
        super().server_bind()


def bind_server(port):
    host = os.getenv("HOST", "0.0.0.0")
    for candidate in (8080, 8081, 0) if port is None else (port,):
        try:
            return WindowsServer((host, candidate), app.Handler)
        except OSError as error:
            if error.winerror not in (10013, 10048) or not candidate:
                raise
            if port is not None:
                sys.exit(f"端口 {port} 已被占用或无法监听，请用 -p 指定其他端口。")


def ready(server):
    scheme = "https" if os.getenv("MAHJONG_TLS_CERT") else "http"
    host, port = server.server_address
    address = "127.0.0.1" if host == "0.0.0.0" else host
    print(f"游戏连接  {scheme}://{address}:{port}")
    if host == "0.0.0.0":
        try:
            for ip in socket.gethostbyname_ex(socket.gethostname())[2]:
                if not ip.startswith("127."):
                    print(f"局域网    {scheme}://{ip}:{port}")
        except OSError:
            print("请用 ipconfig 查看本机的局域网 IPv4 地址。")
    print(f"管理页面  {scheme}://{address}:{port}/admin")
    if not os.getenv("MAHJONG_ADMIN_PASSWORD"):
        print(f"密码文件  {DATA.resolve() / 'admin-password'}")
    print("在「联机对战 → 换服」填写上面的游戏地址。请保持此窗口打开，按 Ctrl+C 停服。")


def main():
    parser = argparse.ArgumentParser(prog="启动服务器.cmd", description="启动竹间麻将联机服务器")
    parser.add_argument("-p", "--port", type=int, default=os.getenv("PORT"), help="指定监听端口，默认优先用 8080")
    port = parser.parse_args().port
    if port is not None and not 1 <= port <= 65535:
        parser.error("端口号应在 1 到 65535 之间。")
    if not (PROJECT / "addons/mcr/bin/mahjong_mcr.dll").is_file():
        sys.exit("缺少 Windows 算番库，请恢复 client/addons/mcr/bin/mahjong_mcr.dll。")

    DATA.mkdir(parents=True, exist_ok=True)
    with (DATA / "launch.lock").open("a+b") as lock:
        lock.seek(0)
        try:
            msvcrt.locking(lock.fileno(), msvcrt.LK_NBLCK, 1)
        except OSError:
            sys.exit(f"已有服务器在使用 {DATA.resolve()}，请先在原窗口按 Ctrl+C 停服。")

        print("正在准备 Godot 裁判…")
        os.environ["GODOT"] = str(godot_editor())
        # Like start.sh, register only the native scorer on a fresh checkout.
        extensions = PROJECT / ".godot/extension_list.cfg"
        if not extensions.exists():
            extensions.parent.mkdir(exist_ok=True)
            extensions.write_text("res://addons/mcr/mcr.gdextension\n", encoding="utf-8")
        server = bind_server(port)
        if port is None and server.server_port != 8080:
            print(f"默认端口 8080 不可用，已自动改用 {server.server_port}。")
        app.main(server=server, on_ready=lambda: ready(server))


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        print("\n服务器已停止。")
    except (OSError, RuntimeError, subprocess.SubprocessError, zipfile.BadZipFile) as error:
        sys.exit(f"服务器启动失败，{error}")
