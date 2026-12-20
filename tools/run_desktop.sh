#!/bin/bash
# Run the game on desktop with the Compatibility renderer (same as the web build).
cd "$(dirname "$0")/.."
GODOT="${GODOT:-.engine/Godot.app/Contents/MacOS/Godot}"
exec "$GODOT" --path . --rendering-method gl_compatibility "$@"
