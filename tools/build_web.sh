#!/bin/bash
# Export the single-threaded Compatibility/WebGL2 build to build/web/
cd "$(dirname "$0")/.."
GODOT="${GODOT:-.engine/Godot.app/Contents/MacOS/Godot}"
mkdir -p build/web
"$GODOT" --headless --path . --import >/dev/null 2>&1
"$GODOT" --headless --path . --export-release "Web" build/web/index.html 2>&1 | grep -iE "error|warning|DONE" 
ls -la build/web/index.html build/web/index.wasm build/web/index.pck
