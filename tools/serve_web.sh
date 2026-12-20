#!/bin/bash
# Serve the web build locally (offline, no special headers needed: single-threaded build).
# Usage: tools/serve_web.sh [port]   then open http://localhost:8060
cd "$(dirname "$0")/../build/web" || { echo "Run tools/build_web.sh first"; exit 1; }
PORT="${1:-8060}"
echo "Serving BAD OMEN web build at http://localhost:$PORT  (Ctrl+C to stop)"
python3 -m http.server "$PORT" --bind 127.0.0.1
