#!/bin/bash
# BLOCKERS #0 regression (needs the real GPU, opens a window): N stress runs of S seconds; fails on any hang.
# usage: tools/gpu_regress.sh [runs=2] [secs=600] [stress args...]   e.g. tools/gpu_regress.sh 2 600 gore=2 events=1
cd "$(dirname "$0")/.."; R=${1:-2}; S=${2:-600}; shift 2 2>/dev/null; rc=0
for i in $(seq 1 "$R"); do
  out=$(tools/stress.sh "regress$i" "$S" "$@"); echo "$out"
  echo "$out" | grep -q "STRESS OK" || rc=1
done
exit $rc
