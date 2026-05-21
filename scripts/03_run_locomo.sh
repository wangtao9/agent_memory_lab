#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
BENCHMARK_DIR="$PROJECT_ROOT/vendor/memory-benchmarks"
ENV_FILE="$PROJECT_ROOT/.env"
RESULTS_DIR="$PROJECT_ROOT/results"
MEM0_PORT="${MEM0_PORT:-8888}"

# --- Parse args ---
RESUME_FLAG=""
MAX_QUESTIONS_FLAG=""
EXTRA_ARGS=()
while [[ $# -gt 0 ]]; do
    case "$1" in
        --resume)
            RESUME_FLAG="--resume"
            shift
            ;;
        --max-questions)
            MAX_QUESTIONS_FLAG="--max-questions $2"
            shift 2
            ;;
        --debug)
            EXTRA_ARGS+=("--debug")
            shift
            ;;
        *)
            echo "Unknown argument: $1"
            echo "Usage: $0 [--resume] [--max-questions N] [--debug]"
            exit 1
            ;;
    esac
done

echo "=== Mem0 LOCOMO Benchmark — Run ==="
echo ""

# --- Prerequisites ---
if [ ! -d "$BENCHMARK_DIR" ]; then
    echo "ERROR: memory-benchmarks repo not found. Run 01_setup_env.sh first."
    exit 1
fi

if [ ! -f "$ENV_FILE" ]; then
    echo "ERROR: .env not found. Run 01_setup_env.sh first."
    exit 1
fi

if grep -q 'sk-your-key-here' "$ENV_FILE" 2>/dev/null || ! grep -q 'OPENAI_API_KEY=.' "$ENV_FILE" 2>/dev/null; then
    echo "ERROR: OPENAI_API_KEY is not set in .env"
    exit 1
fi

# --- Check Mem0 server health ---
if ! curl -sf "http://localhost:${MEM0_PORT}/health" >/dev/null 2>&1; then
    echo "ERROR: Mem0 server is not running on port ${MEM0_PORT}."
    echo "Run 02_start_services.sh first."
    exit 1
fi
echo "OK: Mem0 server is healthy"

# --- Load env ---
set -a
source "$ENV_FILE"
set +a

# --- Prepare results directory ---
mkdir -p "$RESULTS_DIR"

# --- Run benchmark ---
PROJECT_NAME="locomo-oss-repro-$(date +%Y%m%d_%H%M%S)"

echo "Project name: $PROJECT_NAME"
echo "Results dir:  $RESULTS_DIR"
echo ""

cd "$BENCHMARK_DIR"

echo "Running LOCOMO benchmark..."
echo "  Backend:     oss"
echo "  Answerer:    gpt-4o"
echo "  Judge:       gpt-4o"
echo "  Top-k:       200"
echo "  Cutoffs:     10, 20, 50, 200"
echo "  Categories:  1,2,3,4 (multi-hop, temporal, open-domain, single-hop)"
if [ -n "$RESUME_FLAG" ]; then
    echo "  Resume:      yes"
fi
if [ -n "$MAX_QUESTIONS_FLAG" ]; then
    echo "  Max Qs:      $MAX_QUESTIONS_FLAG (quick test mode)"
fi
echo ""

python3 -m benchmarks.locomo.run \
    --project-name "$PROJECT_NAME" \
    --backend oss \
    --answerer-model gpt-4o \
    --judge-model gpt-4o \
    --top-k 200 \
    --top-k-cutoffs 10,20,50,200 \
    --categories 1,2,3,4 \
    --output-dir "$RESULTS_DIR" \
    $RESUME_FLAG \
    $MAX_QUESTIONS_FLAG \
    "${EXTRA_ARGS[@]}"

echo ""
echo "=== Benchmark complete ==="
echo "Results saved to: $RESULTS_DIR"
echo ""
echo "Next: Run 04_collect_results.sh to parse and compare results"
