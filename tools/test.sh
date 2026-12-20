#!/bin/bash
# Headless tests (deterministic fixed 120 fps). Usage: tools/test.sh [movement|combat|enemy|power|echo|rules|all]. Exit code 1 on failure.
cd "$(dirname "$0")/.."
GODOT="${GODOT:-.engine/Godot.app/Contents/MacOS/Godot}"
WHICH="${1:-all}"
rc=0
for t in movement combat enemy power echo rules; do
  if [ "$WHICH" = "all" ] || [ "$WHICH" = "$t" ]; then
    echo "##### $t tests"
    "$GODOT" --headless --path . --fixed-fps 120 res://tests/${t}_test.tscn 2>&1 | grep --line-buffered -v "^\s*$" | grep -E "^(PASS|FAIL|=== |[0-9]+ failed|SCRIPT ERROR|ERROR|  *at:)"
    [ ${PIPESTATUS[0]} -ne 0 ] && rc=1
  fi
done
exit $rc
