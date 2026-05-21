#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
BENCHMARK_DIR="$PROJECT_ROOT/vendor/memory-benchmarks"
ENV_FILE="$PROJECT_ROOT/.env"
MEM0_PORT="${MEM0_PORT:-8888}"

echo "=== Mem0 LOCOMO Benchmark — Start Services ==="
echo ""

# --- Prerequisites ---
if [ ! -d "$BENCHMARK_DIR" ]; then
    echo "ERROR: memory-benchmarks repo not found at $BENCHMARK_DIR"
    echo "Run 01_setup_env.sh first."
    exit 1
fi

if [ ! -f "$ENV_FILE" ]; then
    echo "ERROR: .env file not found at $ENV_FILE"
    echo "Run 01_setup_env.sh first."
    exit 1
fi

if grep -q 'sk-your-key-here' "$ENV_FILE" 2>/dev/null || ! grep -q 'OPENAI_API_KEY=.' "$ENV_FILE" 2>/dev/null; then
    echo "ERROR: OPENAI_API_KEY is not set in .env"
    echo "Edit .env and set your key: $EDITOR $ENV_FILE"
    exit 1
fi
echo "OK: OPENAI_API_KEY is set"

# --- Load env vars ---
set -a
source "$ENV_FILE"
set +a

# --- Check if services already running ---
if curl -sf "http://localhost:${MEM0_PORT}/health" >/dev/null 2>&1; then
    echo "Mem0 server is already running on port ${MEM0_PORT}."
    HEALTH=$(curl -sf "http://localhost:${MEM0_PORT}/health" 2>/dev/null || echo "{}")
    echo "Health: $HEALTH"
    echo ""
    echo "To restart: docker compose -f $BENCHMARK_DIR/docker-compose.yml down && re-run this script"
    exit 0
fi

# --- Start Docker Compose ---
echo "Starting Mem0 server + Qdrant..."
docker compose -f "$BENCHMARK_DIR/docker-compose.yml" --env-file "$ENV_FILE" up -d

# --- Wait for health check ---
echo ""
echo "Waiting for Mem0 server to be ready (timeout: 3 minutes)..."
MAX_WAIT=180
ELAPSED=0
INTERVAL=5

while [ $ELAPSED -lt $MAX_WAIT ]; do
    if curl -sf "http://localhost:${MEM0_PORT}/health" >/dev/null 2>&1; then
        HEALTH=$(curl -sf "http://localhost:${MEM0_PORT}/health" 2>/dev/null || echo "{}")
        echo ""
        echo "Mem0 server is ready!"
        echo "Health: $HEALTH"
        echo ""
        echo "=== Services started ==="
        echo "  Mem0 API:  http://localhost:${MEM0_PORT}"
        echo "  Qdrant:    http://localhost:${QDRANT_PORT:-6333}"
        echo ""
        echo "Next: Run 03_run_locomo.sh to start the benchmark"
        exit 0
    fi
    echo "  Waiting... (${ELAPSED}s / ${MAX_WAIT}s)"
    sleep $INTERVAL
    ELAPSED=$((ELAPSED + INTERVAL))
done

# --- Timeout ---
echo ""
echo "ERROR: Mem0 server did not become healthy within 3 minutes."
echo "Docker logs:"
docker compose -f "$BENCHMARK_DIR/docker-compose.yml" logs --tail=50
exit 1
