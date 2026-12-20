#!/bin/bash
# Reproducible, project-local art tools. Nothing is installed system-wide; no password, no accounts.
#   .engine/Blender.app   Blender 4.5.18 LTS, macOS Intel (blender.org, SHA-256 checked)
#   .engine/venv          Python venv with the pinned packages in tools/art/requirements.txt (PyPI)
# Both live in .engine/, which git ignores. To uninstall: delete those two folders.
set -euo pipefail
cd "$(dirname "$0")/.."
V=4.5.18; F=blender-$V-macos-x64.dmg; B=https://download.blender.org/release/Blender4.5
D="$PWD/.engine/dl/blender"; mkdir -p "$D"
if [ ! -d .engine/Blender.app ]; then
  [ -f "$D/$F" ] || curl -fL -o "$D/$F" "$B/$F"
  curl -fsSL -o "$D/blender-$V.sha256" "$B/blender-$V.sha256"
  (cd "$D" && grep " $F\$" "blender-$V.sha256" | shasum -a 256 -c -)
  M=$(mktemp -d); hdiutil attach "$D/$F" -nobrowse -readonly -mountpoint "$M" -quiet
  cp -R "$M/Blender.app" .engine/Blender.app; hdiutil detach "$M" -quiet
fi
[ -d .engine/venv ] || python3 -m venv .engine/venv
.engine/venv/bin/pip install -q --disable-pip-version-check -r tools/art/requirements.txt
.engine/Blender.app/Contents/MacOS/Blender --version | head -1
.engine/venv/bin/pip list --disable-pip-version-check
