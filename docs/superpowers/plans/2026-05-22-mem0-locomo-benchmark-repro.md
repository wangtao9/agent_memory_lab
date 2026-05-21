# Mem0 LOCOMO Benchmark Reproduction — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Create step-by-step scripts to set up, run, and evaluate the mem0 LOCOMO benchmark locally using the `memory-benchmarks` framework in OSS mode.

**Architecture:** Four shell scripts orchestrate the full pipeline: environment setup (clone + deps), service startup (Docker Compose), benchmark execution (LOCOMO runner), and result collection (JSON parsing + comparison). A Python helper script handles the result parsing since JSON manipulation in bash is fragile.

**Tech Stack:** Bash, Python 3.10+, Docker Compose, OpenAI API (gpt-4o / gpt-4o-mini), mem0ai/memory-benchmarks framework

---

## File Structure

```
agent_memory_lab/
├── README.md                              # Project overview + usage guide
├── .env.example                           # Environment variable template
├── .gitignore                             # Ignore vendor/, results/, .env
├── scripts/
│   ├── 01_setup_env.sh                    # Clone repo, install Python deps
│   ├── 02_start_services.sh               # Docker Compose up, health check
│   ├── 03_run_locomo.sh                   # Run LOCOMO benchmark
│   ├── 04_collect_results.sh              # Parse results, compare with official
│   └── parse_results.py                   # Python helper for JSON result parsing
├── vendor/                                # Cloned repos (gitignored)
│   └── memory-benchmarks/                 # Cloned from mem0ai/memory-benchmarks
└── results/                               # Benchmark output (gitignored)
```

---

### Task 1: Create .gitignore and .env.example

**Files:**
- Create: `.gitignore`
- Create: `.env.example`

- [ ] **Step 1: Create .gitignore**

```gitignore
# Environment
.env

# Cloned vendor repos
vendor/

# Benchmark results
results/

# Python
__pycache__/
*.pyc
.venv/
venv/

# OS
.DS_Store
```

- [ ] **Step 2: Create .env.example**

```
# Required: OpenAI API key for LLM calls (answerer, judge, extraction)
OPENAI_API_KEY=sk-your-key-here

# Optional: Mem0 server port (default: 8888)
# MEM0_PORT=8888

# Optional: Qdrant port (default: 6333)
# QDRANT_PORT=6333

# Optional: Override extraction/embedding models
# LLM_MODEL=gpt-4o-mini
# EMBEDDER_MODEL=text-embedding-3-small
```

- [ ] **Step 3: Commit**

```bash
git add .gitignore .env.example
git commit -m "chore: add .gitignore and .env.example"
```

---

### Task 2: Create 01_setup_env.sh

**Files:**
- Create: `scripts/01_setup_env.sh`

- [ ] **Step 1: Write the setup script**

```bash
#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
VENDOR_DIR="$PROJECT_ROOT/vendor"
BENCHMARK_REPO="https://github.com/mem0ai/memory-benchmarks.git"
BENCHMARK_DIR="$VENDOR_DIR/memory-benchmarks"

echo "=== Mem0 LOCOMO Benchmark — Environment Setup ==="
echo ""

# --- Check prerequisites ---
check_tool() {
    if ! command -v "$1" &>/dev/null; then
        echo "ERROR: $1 is not installed. $2"
        exit 1
    fi
}

check_tool docker "Install Docker: https://docs.docker.com/get-docker/"
check_tool python3 "Install Python 3.10+: https://www.python.org/downloads/"

# Check Docker Compose v2
if ! docker compose version &>/dev/null; then
    echo "ERROR: Docker Compose v2 is not available. Install it: https://docs.docker.com/compose/install/"
    exit 1
fi

# Check Python version >= 3.10
PY_VERSION=$(python3 -c "import sys; print(f'{sys.version_info.major}.{sys.version_info.minor}')")
PY_MAJOR=$(python3 -c "import sys; print(sys.version_info.major)")
PY_MINOR=$(python3 -c "import sys; print(sys.version_info.minor)")
if [ "$PY_MAJOR" -lt 3 ] || { [ "$PY_MAJOR" -eq 3 ] && [ "$PY_MINOR" -lt 10 ]; }; then
    echo "ERROR: Python 3.10+ required, found $PY_VERSION"
    exit 1
fi
echo "OK: Python $PY_VERSION"

# Check pip
if ! python3 -m pip --version &>/dev/null; then
    echo "ERROR: pip is not available for python3"
    exit 1
fi
echo "OK: Docker, Docker Compose, Python $PY_VERSION, pip"

# --- Clone memory-benchmarks repo ---
if [ -d "$BENCHMARK_DIR" ]; then
    echo ""
    echo "Found existing clone at $BENCHMARK_DIR"
    read -rp "Remove and re-clone? [y/N] " choice
    if [[ "$choice" =~ ^[Yy]$ ]]; then
        rm -rf "$BENCHMARK_DIR"
        git clone "$BENCHMARK_REPO" "$BENCHMARK_DIR"
    else
        echo "Using existing clone."
    fi
else
    mkdir -p "$VENDOR_DIR"
    echo ""
    echo "Cloning memory-benchmarks repo..."
    git clone "$BENCHMARK_REPO" "$BENCHMARK_DIR"
fi
echo "OK: memory-benchmarks repo ready"

# --- Install Python dependencies ---
echo ""
echo "Installing Python dependencies..."
python3 -m pip install -r "$BENCHMARK_DIR/requirements.txt"
echo "OK: Python dependencies installed"

# --- Set up .env ---
ENV_FILE="$PROJECT_ROOT/.env"
if [ ! -f "$ENV_FILE" ]; then
    cp "$PROJECT_ROOT/.env.example" "$ENV_FILE"
    echo ""
    echo "WARNING: Created .env from .env.example"
    echo "ACTION REQUIRED: Edit .env and set your OPENAI_API_KEY"
    echo "  $EDITOR $ENV_FILE"
else
    echo ""
    echo "OK: .env already exists"
fi

# --- Verify API key is set ---
if grep -q 'sk-your-key-here' "$ENV_FILE" 2>/dev/null || ! grep -q 'OPENAI_API_KEY=.' "$ENV_FILE" 2>/dev/null; then
    echo ""
    echo "WARNING: OPENAI_API_KEY is not set in .env"
    echo "You must set it before running the benchmark."
    echo "  $EDITOR $ENV_FILE"
else
    echo "OK: OPENAI_API_KEY is set"
fi

echo ""
echo "=== Setup complete ==="
echo "Next: Run 02_start_services.sh to start Mem0 + Qdrant"
```

- [ ] **Step 2: Make it executable**

```bash
chmod +x scripts/01_setup_env.sh
```

- [ ] **Step 3: Commit**

```bash
git add scripts/01_setup_env.sh
git commit -m "feat: add environment setup script"
```

---

### Task 3: Create 02_start_services.sh

**Files:**
- Create: `scripts/02_start_services.sh`

- [ ] **Step 1: Write the services startup script**

```bash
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
```

- [ ] **Step 2: Make it executable**

```bash
chmod +x scripts/02_start_services.sh
```

- [ ] **Step 3: Commit**

```bash
git add scripts/02_start_services.sh
git commit -m "feat: add services startup script"
```

---

### Task 4: Create 03_run_locomo.sh

**Files:**
- Create: `scripts/03_run_locomo.sh`

- [ ] **Step 1: Write the benchmark runner script**

```bash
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
```

- [ ] **Step 2: Make it executable**

```bash
chmod +x scripts/03_run_locomo.sh
```

- [ ] **Step 3: Commit**

```bash
git add scripts/03_run_locomo.sh
git commit -m "feat: add LOCOMO benchmark runner script"
```

---

### Task 5: Create parse_results.py

**Files:**
- Create: `scripts/parse_results.py`

This Python script parses the unified result JSON and prints a comparison table against the official baseline. It's called by `04_collect_results.sh`.

- [ ] **Step 1: Write the result parser**

```python
#!/usr/bin/env python3
"""Parse LOCOMO benchmark results and compare against official baseline."""

import json
import sys
from pathlib import Path


OFFICIAL_BASELINE = {
    "multi-hop": 91.3,
    "temporal": 92.0,
    "open-domain": 72.7,
    "single-hop": 91.2,
    "overall_top200": 92.5,
    "overall_readme": 91.6,
}


def find_latest_result(results_dir: Path) -> Path:
    """Find the most recent locomo result JSON file."""
    candidates = sorted(results_dir.glob("locomo_results_*.json"), reverse=True)
    if not candidates:
        # Also check subdirectories (the framework may nest under predicted_*/ )
        candidates = sorted(results_dir.rglob("locomo_results_*.json"), reverse=True)
    if not candidates:
        print(f"ERROR: No locomo_results_*.json found in {results_dir}", file=sys.stderr)
        sys.exit(1)
    return candidates[0]


def parse_result(result_path: Path) -> dict:
    """Extract per-category and overall accuracy from the result JSON."""
    with open(result_path) as f:
        data = json.load(f)

    metrics = {}

    # Try metrics_by_cutoff format (used by memory-benchmarks framework)
    if "metrics_by_cutoff" in data:
        top200 = data["metrics_by_cutoff"].get("top_200", {})
        overall = top200.get("overall", {})
        metrics["overall_top200"] = overall.get("accuracy", 0.0)

        by_category = top200.get("by_category", {})
        for cat_name, cat_data in by_category.items():
            metrics[cat_name] = cat_data.get("accuracy", 0.0)

    # Try metrics format (newer schema)
    elif "metrics" in data:
        m = data["metrics"]
        by_cutoff = m.get("by_cutoff", {})
        top200 = by_cutoff.get("top_200", {})
        overall = top200.get("overall", {})
        metrics["overall_top200"] = overall.get("accuracy", 0.0)

        by_group = top200.get("by_group", [])
        for group in by_group:
            metrics[group["group_name"]] = group.get("accuracy", 0.0)

    return metrics


def print_comparison(metrics: dict, result_path: Path):
    """Print a comparison table against the official baseline."""
    print("=" * 68)
    print("  LOCOMO Benchmark Results")
    print("=" * 68)
    print(f"  Result file: {result_path}")
    print()
    print(f"  {'Category':<16} {'Our Result':>11} {'Official':>11} {'Delta':>11}")
    print(f"  {'-'*16} {'-'*11} {'-'*11} {'-'*11}")

    categories = ["single-hop", "multi-hop", "open-domain", "temporal"]
    for cat in categories:
        ours = metrics.get(cat)
        official = OFFICIAL_BASELINE.get(cat)
        if ours is not None and official is not None:
            delta = ours - official
            sign = "+" if delta >= 0 else ""
            flag = " *" if abs(delta) > 5.0 else ""
            print(f"  {cat:<16} {ours:>10.1f}% {official:>10.1f}% {sign}{delta:>9.1f}%{flag}")
        elif ours is not None:
            print(f"  {cat:<16} {ours:>10.1f}% {'N/A':>11} {'N/A':>11}")
        else:
            print(f"  {cat:<16} {'N/A':>11} {official:>10.1f}% {'N/A':>11}")

    print(f"  {'-'*16} {'-'*11} {'-'*11} {'-'*11}")

    ours_overall = metrics.get("overall_top200")
    official_overall = OFFICIAL_BASELINE.get("overall_top200")
    if ours_overall is not None and official_overall is not None:
        delta = ours_overall - official_overall
        sign = "+" if delta >= 0 else ""
        flag = " *" if abs(delta) > 5.0 else ""
        print(f"  {'Overall (top200)':<16} {ours_overall:>10.1f}% {official_overall:>10.1f}% {sign}{delta:>9.1f}%{flag}")

    readme_baseline = OFFICIAL_BASELINE.get("overall_readme")
    if ours_overall is not None and readme_baseline is not None:
        delta = ours_overall - readme_baseline
        sign = "+" if delta >= 0 else ""
        print(f"  {'Overall (README)':<16} {ours_overall:>10.1f}% {readme_baseline:>10.1f}% {sign}{delta:>9.1f}%")

    print()
    print("  * Delta > 5.0% from official baseline")
    print()
    print("  Note: Official results are from Mem0 Platform v3 (cloud).")
    print("  OSS results may differ due to model configuration differences.")
    print("=" * 68)

    # Exit code: 0 if overall is within 15% of baseline, 1 otherwise
    if ours_overall is not None and official_overall is not None:
        if abs(ours_overall - official_overall) > 15.0:
            print("\n  WARNING: Overall accuracy deviates >15% from baseline.")
            sys.exit(1)
    sys.exit(0)


def main():
    if len(sys.argv) < 2:
        print("Usage: python3 parse_results.py <results_dir>", file=sys.stderr)
        sys.exit(1)

    results_dir = Path(sys.argv[1])
    if not results_dir.exists():
        print(f"ERROR: Results directory not found: {results_dir}", file=sys.stderr)
        sys.exit(1)

    result_path = find_latest_result(results_dir)
    print(f"  Parsing: {result_path}")
    metrics = parse_result(result_path)
    print_comparison(metrics, result_path)


if __name__ == "__main__":
    main()
```

- [ ] **Step 2: Commit**

```bash
git add scripts/parse_results.py
git commit -m "feat: add result parser with official baseline comparison"
```

---

### Task 6: Create 04_collect_results.sh

**Files:**
- Create: `scripts/04_collect_results.sh`

- [ ] **Step 1: Write the results collection script**

```bash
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
```

- [ ] **Step 2: Make it executable**

```bash
chmod +x scripts/04_collect_results.sh
```

- [ ] **Step 3: Commit**

```bash
git add scripts/04_collect_results.sh
git commit -m "feat: add results collection and comparison script"
```

---

### Task 7: Create README.md

**Files:**
- Modify: `README.md` (replace existing placeholder)

- [ ] **Step 1: Write the project README**

```markdown
# agent_memory_lab

Learning and reproducing memory framework benchmarks. Currently reproducing the LOCOMO benchmark results from [mem0](https://github.com/mem0ai/mem0).

## LOCOMO Benchmark Reproduction

Reproduces the LOCOMO (Long-term Conversational Memory) benchmark using the [memory-benchmarks](https://github.com/mem0ai/memory-benchmarks) framework in OSS mode.

### Official Baseline (Mem0 Platform v3)

| Category         | Accuracy |
|-----------------|----------|
| single-hop       | 91.2%    |
| multi-hop        | 91.3%    |
| open-domain      | 72.7%    |
| temporal         | 92.0%    |
| Overall (top-200)| 92.5%    |

### Prerequisites

- Docker + Docker Compose v2
- Python 3.10+
- OpenAI API key (for gpt-4o answerer/judge + gpt-4o-mini extraction)
- ~$15-30 in OpenAI API costs for a full run
- ~1-3 hours runtime

### Quick Start

```bash
# 1. Set up environment (clone repo, install deps)
./scripts/01_setup_env.sh

# 2. Edit .env with your OpenAI API key
#    OPENAI_API_KEY=sk-...

# 3. Start Mem0 server + Qdrant
./scripts/02_start_services.sh

# 4. Run the LOCOMO benchmark
./scripts/03_run_locomo.sh

# 5. Parse and compare results
./scripts/04_collect_results.sh
```

### Advanced Usage

```bash
# Resume an interrupted run
./scripts/03_run_locomo.sh --resume

# Quick test with limited questions
./scripts/03_run_locomo.sh --max-questions 10

# Debug mode (verbose logging)
./scripts/03_run_locomo.sh --debug

# Stop services
docker compose -f vendor/memory-benchmarks/docker-compose.yml down
```

### Project Structure

```
scripts/
  01_setup_env.sh       Clone memory-benchmarks, install Python deps
  02_start_services.sh  Start Mem0 + Qdrant via Docker Compose
  03_run_locomo.sh      Run LOCOMO benchmark
  04_collect_results.sh Parse results, compare with official baseline
  parse_results.py      Python helper for JSON result parsing
vendor/                 Cloned repos (gitignored)
results/                Benchmark output (gitignored)
```

### Notes

- OSS results may differ from Platform v3 due to model configuration differences
- The benchmark uses gpt-4o for answer generation and judging, gpt-4o-mini for memory extraction
- LOCOMO dataset (10 conversations, 1540 evaluated questions) is auto-downloaded by the framework
- Category 5 (adversarial) questions are excluded from scoring per the benchmark design
```

- [ ] **Step 2: Commit**

```bash
git add README.md
git commit -m "docs: add project README with usage guide"
```

---

### Task 8: Smoke test — verify scripts can run setup and start services

**Files:** None (verification only)

This task verifies the scripts work end-to-end without actually running the full benchmark (which costs money and takes hours). We verify setup, service startup, and a quick test run.

- [ ] **Step 1: Run setup script**

```bash
cd /Users/wt/share/python/agent_memory_lab
./scripts/01_setup_env.sh
```

Expected: Clones `memory-benchmarks` repo, installs Python deps, creates `.env` from template. May warn about unset `OPENAI_API_KEY`.

- [ ] **Step 2: Set a test API key in .env (or skip if already set)**

If `OPENAI_API_KEY` is not set, the user must set it before running `02_start_services.sh`. This step is manual.

- [ ] **Step 3: Start services**

```bash
./scripts/02_start_services.sh
```

Expected: Docker Compose starts Mem0 + Qdrant, health check passes within 3 minutes, prints service URLs.

- [ ] **Step 4: Quick test run (10 questions only)**

```bash
./scripts/03_run_locomo.sh --max-questions 10
```

Expected: Runs LOCOMO benchmark on 10 questions only, produces result JSON in `results/` directory. This validates the full pipeline without the cost/time of a full run.

- [ ] **Step 5: Collect results**

```bash
./scripts/04_collect_results.sh
```

Expected: Finds the result JSON, prints comparison table with official baseline. Since this is only 10 questions, results will not match baseline — this is expected.

- [ ] **Step 6: Stop services**

```bash
docker compose -f vendor/memory-benchmarks/docker-compose.yml down
```

Expected: Docker containers stopped and removed.

- [ ] **Step 7: Final commit with any fixes**

If any issues were found during smoke testing, fix them and commit.

```bash
git add -A
git commit -m "fix: address issues found during smoke test"
```

---

## Self-Review Checklist

**Spec coverage:**
- [x] 01_setup_env.sh: prerequisites check, clone, install deps, .env setup — covered in Task 2
- [x] 02_start_services.sh: Docker Compose up, health check, API key check — covered in Task 3
- [x] 03_run_locomo.sh: run benchmark with correct args, --resume support, --max-questions for testing — covered in Task 4
- [x] 04_collect_results.sh: parse JSON, compare with baseline, print table — covered in Tasks 5-6
- [x] .gitignore and .env.example — covered in Task 1
- [x] README with usage guide — covered in Task 7
- [x] Smoke test — covered in Task 8
- [x] Health check endpoint: `/health` (not `/v1/health`) — corrected in Task 3
- [x] Default models in run.py are `gpt-5`; we override to `gpt-4o` — handled in Task 4
- [x] Result JSON format: `metrics_by_cutoff.top_200` with `by_category` — handled in Task 5

**Placeholder scan:** No TBDs, TODOs, or vague instructions found.

**Type consistency:** All script paths, env var names, CLI flags, and JSON field names are consistent across tasks.
