#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
output="${1:-$PWD/dist}"
mkdir -p "$output"
output="$(cd "$output" && pwd -P)"
stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT

bash build.sh "$stage/built"
app="$stage/built/CodexIsland.app"
version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist")"
name="CodexIsland-$version-macOS-arm64.dmg"
mkdir "$stage/volume"
ditto --norsrc --noextattr "$app" "$stage/volume/CodexIsland.app"
codesign --verify --deep --strict "$stage/volume/CodexIsland.app"
ln -s /Applications "$stage/volume/应用程序"
cat > "$stage/volume/安装说明.txt" <<'TXT'
安装 Codex 灵动岛

1. 把 CodexIsland 图标拖到同一窗口里的「应用程序」。
2. 打开「应用程序」，双击 CodexIsland。
3. 要启用审批提醒，在灵动岛设置中打开「识别 ChatGPT 和 Codex 的审批卡片」，再在 macOS 的「隐私与安全性 → 辅助功能」授权。

适用 Apple 芯片 Mac，macOS 14 或更新版本。
此开发构建未经 Apple 公证，首次打开可能有系统提示。
TXT

if ! hdiutil create -quiet -volname "Codex Island $version" -srcfolder "$stage/volume" \
    -format UDZO -fs HFS+ "$stage/$name"; then
    # The hybrid builder works without access to the disk-image mounting service.
    hdiutil makehybrid -hfs -hfs-volume-name "Codex Island $version" -o "$stage/raw" "$stage/volume"
    python3 - "$stage" <<'PY'
from pathlib import Path
import struct
import sys

stage = Path(sys.argv[1])
image = bytearray((stage / "raw.dmg").read_bytes())
partition = 1024
start, length = struct.unpack_from(">II", image, partition + 8)
assert image[partition + 48:partition + 57] == b"Apple_HFS"
base = start * 512
header = base + 1024
assert image[header:header + 2] == b"H+"
block_size = struct.unpack_from(">I", image, header + 40)[0]
block, count = struct.unpack_from(">II", image, header + 288)
first, last = base + block * block_size, base + (block + count) * block_size
assert first < last <= base + length * 512
catalog = bytes(image[first:last])
# DiscRecording adds (-1, -1) Finder icon locations to unsigned metadata.
# Remove that default location from the generated catalogue for strict codesign verification.
location = bytes.fromhex("00" * 10 + "ff" * 4 + "00" * 18)
assert catalog.count(location) >= 13
image[first:last] = catalog.replace(location, bytes(len(location)))
(stage / "clean.dmg").write_bytes(image)
PY
    hdiutil convert "$stage/clean.dmg" -format UDZO -o "$stage/$name"
fi
hdiutil verify "$stage/$name"
ditto --norsrc --noextattr "$stage/$name" "$output/$name"

for check in check-layout check-sweep check-desktop-events check-pending check-background-turn check-approval-cards; do
    "$app/Contents/MacOS/CodexIsland" "--$check"
done
