#!/bin/bash
# usage: tools/stress.sh <label> <secs> [args...]   prints OK or where the GPU hung
cd "$(dirname "$0")/.."; L=$1; N=$2; shift 2; O="${TMPDIR:-/tmp}/stress_$L.log"
perl -e 'alarm shift; exec @ARGV' $((N + 90)) .engine/Godot.app/Contents/MacOS/Godot --path . ${GODOT_EXTRA:-} res://spike/stress.tscn -- secs=$N "$@" > "$O" 2>&1; rc=$?
if grep -q "STRESS OK" "$O"; then echo "$L: $(grep 'STRESS OK' "$O")"; else echo "$L: FAILED rc=$rc after $(grep -c 'STRESS iter' "$O") iterations: $(grep -m1 -oE 'kIOAccel[A-Za-z]+|SCRIPT ERROR.*' "$O")"; fi
