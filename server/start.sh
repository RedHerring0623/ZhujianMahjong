#!/usr/bin/env bash
set -euo pipefail
umask 077
server_dir="$(cd "$(dirname "$0")" && pwd)"
launch() {
  export MAHJONG_DATA="${MAHJONG_DATA:-$server_dir/data}"
  echo "管理页 /admin，用户名 admin。默认密码文件 $MAHJONG_DATA/admin-password"
  exec python3 "$server_dir/app.py"
}
if [[ -x "$server_dir/runtime/godot" ]]; then
  export GODOT="$server_dir/runtime/godot"
  export MAHJONG_PROJECT="$server_dir/runtime"
  launch
fi
root="$(cd "$(dirname "$0")/.." && pwd)"
cache="${MAHJONG_BUILD:-$root/build/server}"
export MAHJONG_PROJECT="$cache/runtime"
mkdir -p "$cache" "$MAHJONG_PROJECT/addons/mcr/bin"
for tool in python3 cmake c++ curl make; do
  command -v "$tool" >/dev/null || { echo "缺少 $tool。Debian/Ubuntu 可安装 python3 cmake build-essential curl ca-certificates。" >&2; exit 1; }
done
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
args=(-DCMAKE_BUILD_TYPE=Release "-DMAHJONG_EXTENSION_DIR=$MAHJONG_PROJECT/addons/mcr/bin")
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
if [[ "${1:-}" == "--prepare" ]]; then exit 0; fi
launch
