#!/bin/bash
# Rebuild every generated art asset: textures, then models, then Godot import. usage: tools/art/build_all.sh [textures|jumper|arms]
set -e; cd "$(dirname "$0")/../.."; W="${1:-all}"
B=".engine/Blender.app/Contents/MacOS/Blender -b --factory-startup --python-exit-code 1 -P"
run() { $B "$1" 2>&1 | grep -E "tris|exported|Error|error|Traceback|line " || true; }
[ $W = all ] || [ $W = textures ] && .engine/venv/bin/python tools/art/make_textures.py
[ $W = all ] || [ $W = jumper ] && run tools/art/build_jumper.py
[ $W = all ] || [ $W = arms ] && run tools/art/build_arms.py
[ $W = all ] || [ $W = props ] && run tools/art/build_props.py
[ $W = all ] || [ $W = office ] && run tools/art/build_office.py
.engine/Godot.app/Contents/MacOS/Godot --headless --path . --import 2>&1 | grep -iE "error" || true
[ -f assets/textures/head_mask_albedo.png.import ] && tools/art/fix_imports.sh
