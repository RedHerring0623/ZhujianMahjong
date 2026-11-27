"""Start, inspect and stop the Linux backend for one data directory."""
import json
import os
from pathlib import Path
import select
import signal
import subprocess
import sys


DATA = Path(os.environ["MAHJONG_DATA"]).resolve()
STATE = DATA / "server-process.json"
LOG = DATA / "server.log"
BOOT = Path("/proc/sys/kernel/random/boot_id").read_text().strip()


def start_tick(pid):
    try:
        # comm may contain spaces and parentheses. Field 22 is the start time.
        fields = Path(f"/proc/{pid}/stat").read_text().rsplit(")", 1)[1].split()
        return None if fields[0] == "Z" else fields[19]
    except (FileNotFoundError, ProcessLookupError):
        return None


def current():
    if STATE.exists():
        record = json.loads(STATE.read_text())
        if record["boot"] == BOOT and start_tick(record["pid"]) == record["tick"]:
            return record
    return None


def start():
    reader, writer = os.pipe()
    with LOG.open("ab") as log:
        try:
            child = subprocess.Popen([sys.executable, "-u", __file__, "serve", str(writer)],
                                     stdin=subprocess.DEVNULL, stdout=log, stderr=log,
                                     pass_fds=(writer,), start_new_session=True)
        finally:
            os.close(writer)
        try:
            readable, _, _ = select.select([reader], [], [], 180)
            if not readable or os.read(reader, 1) != b"R":
                raise SystemExit(f"后端启动失败，请查看日志 {LOG}")
        except BaseException:
            if child.poll() is None:
                child.terminate()
                child.wait()
            raise
        finally:
            os.close(reader)
    print(f"后端已就绪（PID {child.pid}），端口 {os.getenv('PORT', '8080')}，管理页 /admin。")
    print(f"日志 {LOG}")
    if not os.getenv("MAHJONG_ADMIN_PASSWORD"):
        print(f"管理员 admin 的密码文件 {DATA / 'admin-password'}")


def serve(fd):
    from app import main

    def terminate(*_):
        raise SystemExit(0)

    def ready():
        record = {"pid": os.getpid(), "tick": start_tick(os.getpid()), "boot": BOOT,
                  "port": os.getenv("PORT", "8080")}
        tmp = STATE.with_suffix(".tmp")
        tmp.write_text(json.dumps(record))
        tmp.replace(STATE)
        os.write(fd, b"R")
        os.close(fd)

    signal.signal(signal.SIGTERM, terminate)
    main(on_ready=ready)


def control(command, requested_port=None):
    record = current()
    if command == "start" and not record:
        start()
    elif command == "stop" and record:
        pid = record["pid"]
        # A pidfd pins the target even if it exits and Linux reuses its PID.
        try:
            fd = os.pidfd_open(pid)
            try:
                if current() == record:
                    signal.pidfd_send_signal(fd, signal.SIGTERM)
                    if not select.select([fd], [], [], 15)[0]:
                        raise SystemExit("服务仍在停止，请稍后查看状态。")
            finally:
                os.close(fd)
        except ProcessLookupError:
            pass
        STATE.unlink(missing_ok=True)
        print("后端已停止。")
    elif record:
        print(f"后端运行中（PID {record['pid']}），端口 {record['port']}。日志 {LOG}")
        if requested_port and int(requested_port) != int(record["port"]):
            print("更换端口请先执行 ./start.sh stop，再用新端口启动。", file=sys.stderr)
            return 2
    else:
        if command != "running":
            print("后端未运行。")
        return 0 if command == "stop" else 1
    return 0


if __name__ == "__main__":
    if sys.argv[1] == "serve":
        serve(int(sys.argv[2]))
    else:
        sys.exit(control(*sys.argv[1:]))
