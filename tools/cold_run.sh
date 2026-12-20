#!/bin/bash
# Simulate a FIRST EVER launch: a throwaway copy of Godot with a new bundle id (so macOS gives it an empty Metal
# cache) and an empty HOME (so Godot's own shader/pipeline caches are empty). Touches nothing outside .engine/cold.
# usage: tools/cold_run.sh <scene> [-- args]
cd "$(dirname "$0")/.."
ID="cold$(date +%s)"; D=".engine/cold/$ID"; mkdir -p "$D/home/Library/Application Support"
cp -cR .engine/Godot.app "$D/Godot.app" 2>/dev/null || cp -R .engine/Godot.app "$D/Godot.app"
/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier org.badomen.$ID" "$D/Godot.app/Contents/Info.plist"
codesign --force --deep -s - "$D/Godot.app" 2>/dev/null
HOME="$PWD/$D/home" "$D/Godot.app/Contents/MacOS/Godot" --path . "$@"; rc=$?
rm -rf "$D"; exit $rc
