#!/usr/bin/env bash
# Run independently of the game server and any existing nginx sites.
set -euo pipefail
umask 022

usage() {
  echo "用法：sudo bash $0 -p 8081（端口范围 1–65535）" >&2
  exit 2
}
fail() {
  echo "$*" >&2
  exit 1
}

[[ $# == 2 && $1 == -p && $2 =~ ^[0-9]{1,5}$ ]] || usage
port=$((10#$2))
(( port >= 1 && port <= 65535 )) || usage
(( EUID == 0 )) || fail "请使用 root 或 sudo 运行。"
[[ -d /run/systemd/system ]] || fail "需要使用 systemd 的 Linux 服务器。"

dir=/root/apk/mahjong
service=mahjong-apk.service
unit=/etc/systemd/system/$service
conf=/etc/mahjong-apk/nginx.conf
exec 9>/run/mahjong-apk.lock
flock -n 9 || fail "已有下载服务配置任务正在运行。"
[[ ! -L /root/apk && ! -L $dir ]] || fail "下载目录不能是符号链接。"

if ! command -v nginx >/dev/null; then
  command -v apt-get >/dev/null || fail "请先安装 Nginx 和 iproute2，再运行本脚本。"
  [[ $(systemctl show -p LoadState --value nginx.service) == not-found ]] ||
    fail "已有 nginx 服务，请先检查 nginx 可执行文件。"
  apt-get update
  # Keep the package's default site from opening port 80 during installation.
  (
    mkdir -p /run/systemd/system/nginx.service.d
    guard=$(mktemp /run/systemd/system/nginx.service.d/mahjong-XXXXXX.conf)
    trap 'rm -f -- "$guard"; systemctl daemon-reload' EXIT
    printf '[Unit]\nConditionPathExists=!%s\n' "$guard" > "$guard"
    DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends nginx iproute2
    systemctl disable nginx.service
  )
fi
nginx=$(command -v nginx)
command -v ss >/dev/null || fail "请先安装 iproute2。"
listeners=$(ss -Hlnpt "sport = :$port")
if [[ -n $listeners ]]; then
  pid=$(systemctl show -p MainPID --value "$service")
  [[ $pid != 0 && $listeners == *"pid=$pid,"* ]] || fail "端口 $port 已被占用，请用 -p 选择其他端口。"
fi

mkdir -p "$dir"
# Only the final directory is mounted into the worker's private namespace.
chmod a+x "$dir"
find "$dir" -maxdepth 1 -type f ! -name '.*' -iname '*.apk' -exec chmod a+r -- {} +

tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
cat > "$tmp/nginx.conf" <<EOF
pid nginx.pid;
error_log stderr;
events {}
http {
    access_log off;
    sendfile on;
    client_body_temp_path body;
    proxy_temp_path proxy;
    fastcgi_temp_path fastcgi;
    uwsgi_temp_path uwsgi;
    scgi_temp_path scgi;
    server {
        listen $port;
        root /run/mahjong-apk/files;
        location ~* ^/[^./][^/]*\.apk$ {
            disable_symlinks on;
            try_files \$uri =404;
            default_type application/vnd.android.package-archive;
            add_header Content-Disposition attachment;
            add_header Cache-Control no-cache;
        }
        location / { return 404; }
    }
}
EOF
"$nginx" -t -q -p "$tmp/" -c "$tmp/nginx.conf"

cat > "$tmp/$service" <<EOF
[Unit]
Description=Mahjong APK downloads
After=network.target

[Service]
Type=forking
DynamicUser=yes
RuntimeDirectory=mahjong-apk
BindReadOnlyPaths=$dir:/run/mahjong-apk/files
AmbientCapabilities=CAP_NET_BIND_SERVICE
PIDFile=/run/mahjong-apk/nginx.pid
ExecStart=$nginx -p /run/mahjong-apk/ -c $conf
KillSignal=SIGQUIT

[Install]
WantedBy=multi-user.target
EOF

if ! cmp -s "$tmp/nginx.conf" "$conf" || ! cmp -s "$tmp/$service" "$unit"; then
  install -Dm644 "$tmp/nginx.conf" "$conf"
  install -m644 "$tmp/$service" "$unit"
  systemctl daemon-reload
  systemctl enable "$service"
  systemctl restart "$service"
else
  systemctl enable --now "$service"
fi

echo "下载服务已启动，请在安全组和防火墙放行 TCP $port。"
echo "将 APK 放在 $dir，文件名作为下载路径。"
echo "下载链接示例：http://服务器公网IP:$port/mahjong.apk"
