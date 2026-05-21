#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
RESULTS_DIR="$PROJECT_ROOT/results"

echo "=== Mem0 LOCOMO Benchmark — Collect Results ==="
echo ""

# --- Check results directory ---
if [ ! -d "$RESULTS_DIR" ]; then
    echo "ERROR: Results directory not found at $RESULTS_DIR"
    echo "Run 03_run_locomo.sh first."
    exit 1
fi

# --- Count result files ---
RESULT_COUNT=$(find "$RESULTS_DIR" -name "locomo_results_*.json" 2>/dev/null | wc -l | tr -d ' ')
if [ "$RESULT_COUNT" -eq 0 ]; then
    echo "ERROR: No result files (locomo_results_*.json) found in $RESULTS_DIR"
    echo "The benchmark may still be running, or it may have failed."
    echo ""
    echo "Check for partial results:"
    find "$RESULTS_DIR" -name "*.json" -type f 2>/dev/null | head -20
    exit 1
fi

echo "Found $RESULT_COUNT result file(s) in $RESULTS_DIR"
echo ""

# --- Run parser ---
python3 "$SCRIPT_DIR/parse_results.py" "$RESULTS_DIR"
