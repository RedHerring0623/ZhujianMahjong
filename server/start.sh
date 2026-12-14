#!/usr/bin/env bash
set -euo pipefail
umask 077
server_dir="$(cd "$(dirname "$0")" && pwd)"
usage() {
  echo "用法: $0 [start|--foreground] [-p 端口]，或 $0 status|stop|--prepare" >&2
  exit 2
}
mode=""
port=""
while (( $# )); do
  case "$1" in
    -p)
      if [[ ! ${2:-} =~ ^[0-9]{1,5}$ ]] || (( 10#$2 < 1 || 10#$2 > 65535 )); then
        echo "-p 需要 1 到 65535 之间的端口号。" >&2
        exit 2
      fi
      [[ -z "$port" ]] || usage
      port=$((10#$2))
      shift 2 ;;
    start|status|stop|--prepare|--foreground)
      [[ -z "$mode" ]] || usage
      mode=$1
      shift ;;
    *) usage ;;
  esac
done
mode=${mode:-start}
if [[ -n "$port" ]]; then
  [[ "$mode" == start || "$mode" == --foreground ]] || usage
  export PORT="$port"
fi
export MAHJONG_DATA="${MAHJONG_DATA:-$server_dir/data}"
bundled="$server_dir/runtime/godot"

has_python() {
  python3 -c 'import sqlite3, ssl, sys; sys.exit(sys.version_info < (3, 9))' >/dev/null 2>&1
}
has_cmake() {
  local version
  version=$(cmake --version 2>/dev/null) || return 1
  [[ $version =~ ^cmake\ version\ ([0-9]+)\.([0-9]+) ]] &&
    (( BASH_REMATCH[1] > 3 || (BASH_REMATCH[1] == 3 && BASH_REMATCH[2] >= 20) ))
}
missing_packages() {
  packages=()
  has_python || packages+=(python3 libpython3-stdlib)
  command -v flock >/dev/null || packages+=(util-linux)
  if [[ ! -x "$bundled" && "$mode" != status && "$mode" != stop ]]; then
    has_cmake || packages+=(cmake)
    if ! command -v c++ >/dev/null || ! command -v make >/dev/null; then packages+=(build-essential); fi
    command -v curl >/dev/null || packages+=(curl)
    if command -v apt-get >/dev/null && [[ ! -s /etc/ssl/certs/ca-certificates.crt ]]; then packages+=(ca-certificates); fi
  fi
}
missing_packages
if (( ${#packages[@]} )); then
  echo "需要安装依赖: ${packages[*]}"
  command -v apt-get >/dev/null || { echo "当前系统没有 apt-get，请先安装上述依赖。" >&2; exit 1; }
  elevate=()
  if (( EUID != 0 )); then
    command -v sudo >/dev/null || { echo "安装系统依赖需要 root 或 sudo。" >&2; exit 1; }
    elevate=(sudo)
  fi
  (
    umask 022
    "${elevate[@]}" apt-get update
    "${elevate[@]}" env DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends "${packages[@]}"
  )
  missing_packages
  if (( ${#packages[@]} )); then
    echo "安装后仍缺少可用的依赖: ${packages[*]}（Python 需 3.9+ 并带 SQLite，源码构建需 CMake 3.20+）。" >&2
    exit 1
  fi
fi

if [[ "$mode" != --prepare ]]; then
  mkdir -p "$MAHJONG_DATA"
  exec 9>"$MAHJONG_DATA/launch.lock"
  flock 9
  if [[ "$mode" == status || "$mode" == stop ]]; then
    exec python3 "$server_dir/background.py" "$mode"
  fi
  if [[ "$mode" == start ]]; then
    if python3 "$server_dir/background.py" running "$port"; then exit 0; else result=$?; fi
    # Exit code 1 means the data directory has no running backend.
    if (( result != 1 )); then exit "$result"; fi
  fi
fi
launch() {
  if [[ "$mode" == --prepare ]]; then exit 0; fi
  if [[ "$mode" == --foreground ]]; then exec python3 "$server_dir/app.py" 9>&-; fi
  # Give the daemon its own system scope on a systemd host, outside root's SSH session.
  if (( EUID == 0 )) && [[ -d /run/systemd/system ]] && command -v systemd-run >/dev/null; then
    systemd-run --system --scope --quiet --slice=system.slice python3 "$server_dir/background.py" start
  else
    python3 "$server_dir/background.py" start
  fi
  exit 0
}
if [[ -x "$bundled" ]]; then
  export GODOT="$bundled"
  export MAHJONG_PROJECT="$server_dir/runtime"
  launch
fi
root="$(cd "$(dirname "$0")/.." && pwd)"
cache="${MAHJONG_BUILD:-$root/build/server}"
export MAHJONG_PROJECT="$cache/runtime"
mkdir -p "$cache" "$MAHJONG_PROJECT/addons/mcr/bin"
# Serialize preparation even when several data directories share a build cache.
exec 8>"$cache/build.lock"
flock 8
if [[ -z "${GODOT:-}" ]]; then
  if [[ "$(uname -m)" != x86_64 ]]; then
    echo "请通过 GODOT 指定适用于当前架构的 Godot 4.7.2。" >&2
    exit 1
  fi
  export GODOT="$cache/Godot_v4.7.2-stable_linux.x86_64"
  if [[ ! -x "$GODOT" ]]; then
    filename="Godot_v4.7.2-stable_linux.x86_64.zip"
    curl -fL --retry 3 "https://godot-releases.nbg1.your-objectstorage.com/4.7.2-stable/$filename" -o "$cache/$filename.part"
    echo "cadd3204e728a35d3f13adb7fd0d7902636b79f6b95c40c265eb73b6c35329e4  $cache/$filename.part" | sha256sum -c -
    python3 -m zipfile -e "$cache/$filename.part" "$cache"
    chmod 700 "$GODOT"
  fi
fi
if [[ "$("$GODOT" --version)" != 4.7.2.* ]]; then echo "需要 Godot 4.7.2" >&2; exit 1; fi
args=(-DCMAKE_BUILD_TYPE=Release -DMAHJONG_LOCAL_DB=OFF "-DMAHJONG_EXTENSION_DIR=$MAHJONG_PROJECT/addons/mcr/bin")
if [[ -n "${GODOT_CPP_SOURCE:-}" ]]; then args+=("-DFETCHCONTENT_SOURCE_DIR_GODOTCPP=$GODOT_CPP_SOURCE"); fi
config="$(printf '%s\n' "${args[@]}"; sha256sum "$root/client/native/profile.json")"
if [[ ! -f "$cache/native/CMakeCache.txt" || ! -f "$cache/native-settings" || "$config" != "$(cat "$cache/native-settings")" ]]; then
  cmake -S "$root/client/native" -B "$cache/native" "${args[@]}"
  printf '%s\n' "$config" > "$cache/native-settings"
fi
cmake --build "$cache/native" --target mahjong_mcr --parallel "${BUILD_JOBS:-2}"
cp -R "$root/client/game" "$MAHJONG_PROJECT/"
cp "$root/client/addons/mcr/mcr.gdextension" "$MAHJONG_PROJECT/addons/mcr/"
printf 'config_version=5\n[application]\nconfig/name="Mahjong Server"\n[rendering]\nrenderer/rendering_method="gl_compatibility"\n' > "$MAHJONG_PROJECT/project.godot"
# The headless runtime needs only the rule scripts and this native extension.
mkdir -p "$MAHJONG_PROJECT/.godot"
printf '%s\n' 'res://addons/mcr/mcr.gdextension' > "$MAHJONG_PROJECT/.godot/extension_list.cfg"
exec 8>&-
launch
