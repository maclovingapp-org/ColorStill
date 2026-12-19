#!/usr/bin/env bash
# Measures ColorStill against a large temporary library (never your real one).
# Builds a separate release binary with -DBENCHMARK (normal builds contain no benchmark code),
# runs it RUNS times, and prints each run plus WindowServer CPU used during the run.
#
# Usage: script/benchmark.sh [RUNS]   (default 3). A ColorStill window appears for ~25 s per run.

set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RUNS="${1:-3}"
BUILD="$ROOT/.build-bench"

echo "Building benchmark binary…"
(cd "$ROOT" && swift build -c release --product ColorStill --build-path "$BUILD" -Xswiftc -DBENCHMARK) >/dev/null
BIN="$(cd "$ROOT" && swift build -c release --product ColorStill --build-path "$BUILD" --show-bin-path)/ColorStill"

ws_cpu() { ps -o time= -p "$(pgrep -x WindowServer | head -1)" | awk -F'[:.]' '{ print ($1*60 + $2) + ("0." $3) }'; }

for i in $(seq 1 "$RUNS"); do
  before="$(ws_cpu)"
  line="$("$BIN" 2>/dev/null | grep BENCHMARK_RESULTS || true)"
  after="$(ws_cpu)"
  [[ -n "$line" ]] || { echo "run $i: no results" >&2; exit 1; }
  echo "run $i: ${line#BENCHMARK_RESULTS } windowserver_cpu_s=$(echo "$after - $before" | bc)"
done
