#!/bin/bash
# run a command with a HARD time limit (Godot ignores SIGALRM, so `perl alarm` is not enough). usage: run_timeout.sh <secs> cmd...
secs=$1; shift
"$@" &
pid=$!
( sleep "$secs"; if kill -0 $pid 2>/dev/null; then echo "TIMEOUT after ${secs}s: $*" >&2; kill -9 $pid; fi ) &
watch=$!
wait $pid; rc=$?
# kill the watcher AND its sleep: an orphaned sleep keeps the caller's output pipe open (every suite then idled to its limit)
pkill -P $watch 2>/dev/null; kill $watch 2>/dev/null; wait $watch 2>/dev/null
exit $rc
