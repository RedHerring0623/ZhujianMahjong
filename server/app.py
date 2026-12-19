import base64
import hmac
import html
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import os
import secrets
import time
from urllib.parse import parse_qs

import service as s
import lobby
import community


class Handler(BaseHTTPRequestHandler):
    server_version = "Mahjong"

    def log_request(self, code="-", size="-"):
        if self.path != "/api/state" or code != 200:
            super().log_request(code, size)

    def send_body(self, status, data, mime="application/json", headers=()):
        if mime == "application/json":
            data = json.dumps(data, ensure_ascii=False)
        payload = data.encode()
        self.send_response(status)
        self.send_header("Content-Type", mime + "; charset=utf-8")
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("Content-Length", str(len(payload)))
        for key, value in headers:
            self.send_header(key, value)
        self.end_headers()
        self.wfile.write(payload)

    def admin(self):
        expected = "Basic " + base64.b64encode(("admin:"+self.server.password).encode()).decode()
        if hmac.compare_digest(expected.encode(), self.headers.get("Authorization","").encode()):
            return True
        self.send_body(401,"请使用管理员账号登录","text/plain",[("WWW-Authenticate",'Basic realm="Mahjong admin"')])
        return False

    def do_GET(self):
        if self.path == "/health":
            return self.send_body(200,{"ok":True})
        if self.path not in ("/","/admin"):
            return self.send_body(404,{"error":"页面不存在"})
        if not self.admin():
            return
        with s.database() as db:
            users = db.execute("SELECT name,points FROM users ORDER BY points DESC,name").fetchall()
            codes = db.execute("""SELECT code,name FROM invites LEFT JOIN users ON id=used_by
                ORDER BY invites.rowid DESC""").fetchall()
            rooms = db.execute("SELECT code,status FROM rooms ORDER BY rowid DESC").fetchall()
            csrf = self.server.csrf
            def form(path, label, code=""):
                return (f'<form method="post" action="/admin/{path}"><input type="hidden" name="csrf" value="{csrf}">'
                        f'<input type="hidden" name="code" value="{code}"><button>{label}</button></form>')
            def table(head,rows):
                return "<table><tr>"+"".join("<th>"+c+"</th>" for c in head)+"</tr>"+"".join(
                    "<tr>"+"".join("<td>"+str(v)+"</td>" for v in row)+"</tr>" for row in rows)+"</table>"
            body = "<h1>竹间麻将 <small>服务端管理</small></h1><h2>注册邀请码</h2>"+form("invite","生成一次性邀请码")
            body += table(["邀请码","使用者"],[(c,html.escape(n) if n else "可使用") for c,n in codes])
            body += "<h2>玩家积分</h2>"+table(["用户名","累计积分"],[(html.escape(n),p) for n,p in users])
            statuses = {"waiting":"等候中","playing":"对局中","finished":"已结算","closed":"已解散"}
            body += "<h2>房间</h2>"+table(["房间码","状态","成员","操作"],[
                (code,statuses[state],"、".join(html.escape(p["name"]) for p in s.members(db,code)),
                 form("close","解散房间",code) if state in ("waiting","playing") else "") for code,state in rooms])
        self.send_body(200,"""<!doctype html><html lang="zh-CN"><meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1"><title>竹间麻将 · 管理</title>
        <style>body{background:#102d27;color:#f0ebdc;font:16px system-ui;max-width:960px;margin:4vh auto;padding:20px}
        small{font:16px system-ui;color:#daba7f}table{width:100%;border-collapse:collapse;background:#183a32}
        td,th{text-align:left;padding:12px;border-bottom:1px solid #395a4e}h2{margin-top:36px}
        button{background:#dfc58e;color:#19352c;border:0;padding:10px 18px;border-radius:6px;cursor:pointer}
        form{margin:8px 0}</style>"""+body+"</html>","text/html")

    def do_POST(self):
        try:
            length = int(self.headers.get("Content-Length",0))
            if not 0 <= length <= 8192:
                raise s.Rejected("请求过大",413)
            if self.path.startswith("/admin/") and not self.admin():
                return
            raw = self.rfile.read(length).decode()
            if self.path.startswith("/admin/"):
                form = parse_qs(raw)
                if form.get("csrf") != [self.server.csrf]:
                    raise s.Rejected("请刷新管理页",403)
                with s.database(True) as db:
                    if self.path == "/admin/invite":
                        s.issue_invite(db)
                    elif self.path == "/admin/close":
                        code = form.get("code",[""])[0]
                        lobby.close(db, code)
                    else:
                        raise s.Rejected("页面不存在",404)
                return self.send_body(303,"","text/plain",[("Location","/admin")])
            if not self.path.startswith("/api/"):
                raise s.Rejected("接口不存在",404)
            route = self.path[5:]
            body = json.loads(raw)
            if not isinstance(body,dict):
                raise s.Rejected("请求格式无效")
            with s.database(route not in ("state","lobby") and route not in community.PROFILE_ROUTES) as db:
                if route in ("register","login"):
                    data = s.credentials(db,route,body)
                else:
                    token = self.headers.get("Authorization","").removeprefix("Bearer ")
                    uid = s.identify(db,token)
                    if route == "lobby":
                        data = {"rooms":lobby.directory(db,uid,body.get("modset",""))}
                    elif route in community.PROFILE_ROUTES:
                        data = community.read(db,uid,route,body)
                    elif route == "pulse":
                        db.execute("UPDATE sessions SET seen=? WHERE token=?", (int(time.time()),s.token_key(token)))
                        data = {"now":int(time.time()), "online":db.execute("SELECT count(DISTINCT uid) FROM sessions WHERE seen>=? AND expires>?",
                                (int(time.time())-lobby.ONLINE_WINDOW,int(time.time()))).fetchone()[0]}
                    elif route == "logout":
                        db.execute("DELETE FROM sessions WHERE token=?",(s.token_key(token),))
                        data = {}
                    else:
                        if route in community.ROUTES:
                            community.update(db,uid,route,body)
                        elif route in lobby.ROOM_ROUTES or route in ("start","move","end_match"):
                            s.room_action(db,uid,route,body)
                        elif route!="state":
                            raise s.Rejected("接口不存在",404)
                        data = s.dashboard(db,uid,body.get("modset",""))
            self.send_body(200,data)
        except s.Rejected as error:
            self.send_body(error.status,{"error":str(error)})
        except (UnicodeError, ValueError):
            self.send_body(400,{"error":"请求格式无效"})
        except (ConnectionResetError,BrokenPipeError):
            pass
        except Exception:
            import traceback
            traceback.print_exc()
            self.send_body(503,{"error":"服务暂时不可用，请重试"})


def main(on_ready=None):
    password = s.initialize()
    server = ThreadingHTTPServer((os.getenv("HOST","0.0.0.0"), int(os.getenv("PORT","8080"))),Handler)
    cert, key = os.getenv("MAHJONG_TLS_CERT"), os.getenv("MAHJONG_TLS_KEY")
    if cert or key:
        import ssl
        context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        context.load_cert_chain(cert,key)
        server.socket = context.wrap_socket(server.socket,server_side=True)
    s.engine.run({"names":["东","南","西","北"]})
    server.password = password
    server.csrf = secrets.token_urlsafe(32)
    print(f"麻将服务已启动，端口 {server.server_port}。管理页 /admin，用户名 admin。",flush=True)
    try:
        if on_ready:
            on_ready()
        server.serve_forever()
    finally:
        server.server_close()
        s.engine.close()


if __name__ == "__main__":
    main()
