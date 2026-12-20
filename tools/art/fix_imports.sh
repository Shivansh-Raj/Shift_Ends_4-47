#!/bin/bash
# 3D textures need mipmaps + GPU compression (Godot's default import for PNG is a 2D sprite). Run after adding textures.
cd "$(dirname "$0")/../.."
for f in assets/textures/*.png.import; do
  sed -i '' -e 's/^mipmaps\/generate=.*/mipmaps\/generate=true/' -e 's/^compress\/mode=.*/compress\/mode=2/' -e 's/^compress\/high_quality=.*/compress\/high_quality=true/' -e 's/^detect_3d\/compress_to=.*/detect_3d\/compress_to=0/' "$f"
  case "$f" in *_normal.png.import) sed -i '' -e 's/^compress\/normal_map=.*/compress\/normal_map=1/' "$f";; esac
done
.engine/Godot.app/Contents/MacOS/Godot --headless --path . --import 2>&1 | grep -iE "error" || true
