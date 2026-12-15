"""Private framed connection to the headless Godot rule engine."""
import hmac
import json
import os
from pathlib import Path
import secrets
import socket
import struct
import subprocess
import threading

ROOT = Path(__file__).resolve().parent
PROJECT = Path(os.getenv("MAHJONG_PROJECT", ROOT.parent / "client"))


class Engine:
    def __init__(self):
        self.lock = threading.Lock()
        self.process = None
        self.sock = None

    def close(self):
        if self.sock:
            try:
                self.sock.sendall(struct.pack("<I", 0))
                self.process.wait(timeout=1)
            except (OSError, subprocess.TimeoutExpired):
                pass
            self.sock.close()
            self.sock = None
        if self.process:
            if self.process.poll() is None:
                self.process.kill()
            self.process.wait()
            self.process = None

    def read(self):
        def exact(length):
            parts = bytearray()
            while len(parts) < length:
                part = self.sock.recv(length - len(parts))
                if not part:
                    raise ConnectionError("Godot closed the connection")
                parts.extend(part)
            return parts
        length, = struct.unpack("<I", exact(4))
        return exact(length).decode()

    def start(self):
        with socket.socket() as listener:
            listener.bind(("127.0.0.1", 0))
            listener.listen()
            listener.settimeout(15)
            key = secrets.token_urlsafe(32)
            env = dict(os.environ, MAHJONG_WORKER_PORT=str(listener.getsockname()[1]), MAHJONG_WORKER_KEY=key)
            # A referee uses only the operator's directory, never a desktop profile.
            env["MAHJONG_MODS"] = env.get("MAHJONG_MODS") or str(ROOT / "mods")
            self.process = subprocess.Popen(
                [os.getenv("GODOT", "godot"), "--headless", "--path", str(PROJECT),
                 "--script", str(ROOT / "worker.gd")], env=env)
            self.sock, _ = listener.accept()
            self.sock.settimeout(60)
            if not hmac.compare_digest(self.read(), key):
                raise ConnectionError("Invalid worker handshake")

    def run(self, message):
        data = json.dumps(message, ensure_ascii=False).encode()
        with self.lock:
            for attempt in range(2):
                try:
                    if not self.sock:
                        self.start()
                    self.sock.sendall(struct.pack("<I", len(data)) + data)
                    return json.loads(self.read())
                except (OSError, ValueError):
                    self.close()
                    if attempt:
                        raise
