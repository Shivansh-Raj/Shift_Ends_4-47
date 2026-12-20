#!/bin/bash
# M4 soak in the background, in parallel chunks. usage: tools/soak.sh <total_runs> <secs> <parallel>   results: build/soak/*.jsonl
cd "$(dirname "$0")/.."; N=${1:-200}; S=${2:-180}; P=${3:-2}; mkdir -p build/soak; per=$(( (N + P - 1) / P ))
for p in $(seq 0 $((P - 1))); do
  .engine/Godot.app/Contents/MacOS/Godot --headless --path . --fixed-fps 120 res://tests/soak_test.tscn -- runs=$per secs=$S start=$((p * per)) out=build/soak/part$p.jsonl > build/soak/part$p.log 2>&1 &
done
wait
cat build/soak/part*.log | grep -E "^(PASS|FAIL)" ; cat build/soak/part*.jsonl | wc -l
