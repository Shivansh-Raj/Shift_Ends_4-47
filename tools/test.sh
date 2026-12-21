#!/bin/bash
# Headless tests (deterministic fixed 120 fps). Usage: tools/test.sh [movement|combat|enemy|power|echo|rules|run|m2|runbot|all]. Exit code 1 on failure.
cd "$(dirname "$0")/.."
GODOT="${GODOT:-.engine/Godot.app/Contents/MacOS/Godot}"
WHICH="${1:-all}"
rc=0
# new class_names only resolve after an import; a scene that fails to parse would otherwise hang forever (hence the alarm)
"$GODOT" --headless --path . --import 2>&1 | grep -E "SCRIPT ERROR|Parse Error|Compile Error" && echo "IMPORT ERRORS (above)"
for t in movement combat enemy power echo rules run m2 m3 m4 m5 m6 m7 runbot stability gore events dread story variety; do
  if [ "$WHICH" = "all" ] || [ "$WHICH" = "$t" ]; then
    echo "##### $t tests"
    tools/run_timeout.sh "${TEST_TIMEOUT:-300}" "$GODOT" --headless --path . --fixed-fps 120 res://tests/${t//runbot/run_bot}_test.tscn 2>&1 | grep --line-buffered -v "^\s*$" | grep -E "^(PASS|FAIL|=== |COVERAGE|FREE RUN|FIGHT RUN|CHAOS|   t=|   FLAG|[0-9]+ failed|SCRIPT ERROR|ERROR|  *at:)"
    st=${PIPESTATUS[0]}; if [ $st -ne 0 ]; then rc=1; echo "FAIL  suite $t exited with $st (142 = timed out)"; fi
  fi
done
exit $rc
