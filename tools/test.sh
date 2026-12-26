#!/bin/bash
# Headless tests (deterministic fixed 120 fps). Usage: tools/test.sh [movement|combat|enemy|power|echo|rules|run|m2|runbot|office_smoke|...|all]. Exit code 1 on failure.
cd "$(dirname "$0")/.."
GODOT="${GODOT:-.engine/Godot.app/Contents/MacOS/Godot}"
WHICH="${1:-all}"
rc=0
# new class_names only resolve after an import; a scene that fails to parse would otherwise hang forever (hence the alarm)
"$GODOT" --headless --path . --import 2>&1 | grep -E "SCRIPT ERROR|Parse Error|Compile Error" && echo "IMPORT ERRORS (above)"
for t in movement combat enemy power echo rules run m2 m3 m4 m5 m6 m7 runbot stability gore events dread story variety menu office_smoke office_walk office_core office_task office_policy office_desk office_paper_slice office_feedback office_meeting office_floors office_t1 office_t2 office_h1 office_h2 office_r1 office_t3 office_r2 office_h3 office_fixes office_h4 office_h5 office_h7 office_h9 office_h8 office_tuning runner_align; do
  if [ "$WHICH" = "all" ] || [ "$WHICH" = "$t" ]; then
    echo "##### $t tests"
    log="${TMPDIR:-/tmp}/bad_omen_test_$t.log"
    tools/run_timeout.sh "${TEST_TIMEOUT:-300}" "$GODOT" --headless --path . --fixed-fps 120 res://tests/${t//runbot/run_bot}_test.tscn > "$log" 2>&1
    st=$?
    grep -v "^\s*$" "$log" | grep -E "^(PASS|FAIL|=== |COVERAGE|FREE RUN|FIGHT RUN|CHAOS|   t=|   FLAG|[0-9]+ failed|SCRIPT ERROR|ERROR|  *at:)" | grep -v "^SCRIPT ERROR"
    if [ $st -ne 0 ]; then rc=1; echo "FAIL  suite $t exited with $st (142 = timed out)"; fi
    # a suite that "passes" while throwing is not passing: any script error fails it
    n=$(grep -c "SCRIPT ERROR" "$log")
    if [ "$n" -gt 0 ]; then rc=1; echo "FAIL  suite $t raised $n script errors:"; grep -A1 "SCRIPT ERROR" "$log" | grep -E "SCRIPT|at:" | sort | uniq -c | sort -rn | head -6; fi
    rm -f "$log"
  fi
done
exit $rc
