#!/usr/bin/env bash
# Export a committed game into its own local, ad-hoc signed macOS bundle.
# Never change the editor project name (it owns the classic user:// directory).
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"
godot="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
revision="$(git rev-parse HEAD)"
name="北岭县失序"
src="$(mktemp -d "${TMPDIR:-/tmp}/beiling.XXXXXXXX")"
trap 'rm -rf "$src"' EXIT
git archive "$revision" -- project.godot export_presets.cfg default_bus_layout.tres \
  icon.svg icon.svg.import scripts assets scenes shaders web | tar -xf - -C "$src"

# Stage the macOS identity only in the disposable source copy.
grep -q '^run/main_scene="res://scenes/outbreak.tscn"' "$src/project.godot"
sed -i '' 's|^config/name=.*|config/name="围城余生 · 北岭县失序"|' "$src/project.godot"
cat >>"$src/export_presets.cfg" <<'PRESET'

[preset.2]

name="macOS"
platform="macOS"
runnable=true
export_filter="all_resources"
include_filter="assets/fonts/LICENSE.txt"
exclude_filter="references/*, tests/*, build/*, tools/*, web/*, *.md"
export_path="北岭县失序.app"
script_export_mode=2

[preset.2.options]

binary_format/architecture="universal"
application/bundle_identifier="io.github.cfngc4594.thisplagueofours.outbreak"
application/short_version="1.0"
application/version="1.0"
codesign/codesign=1
notarization/notarization=0
PRESET

mkdir -p build/outbreak
out="$(mktemp -d "$root/build/outbreak/mac-${revision:0:7}.XXXXXX")"
printf '正在打包 %s\n%s\n' "$revision" "$out"
printf '%s\n' "$revision" >"$out/revision.txt"
app="$out/$name.app"
archive="$out/$name-macOS.zip"
"$godot" --headless --path "$src" --import >"$out/import.log" 2>&1
"$godot" --headless --path "$src" --export-release macOS "$app" >"$out/export.log" 2>&1
if grep -E 'ERROR:|instances leaked|resources still in use' "$out"/{import,export}.log; then
  exit 1
fi
codesign --verify --deep --strict "$app"
ditto -c -k --sequesterRsrc --keepParent "$app" "$archive"
unzip -tq "$archive"
ditto -x -k "$archive" "$src/unpacked"
codesign --verify --deep --strict "$src/unpacked/$name.app"
printf '本地试玩版已导出\n%s\n%s\n' "$app" "$archive"
