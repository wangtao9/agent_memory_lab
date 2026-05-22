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

# Check pip, try to install if missing
if ! python3 -m pip --version &>/dev/null; then
    echo "pip not found, attempting to install via ensurepip..."
    if python3 -m ensurepip --default-pip &>/dev/null; then
        echo "OK: pip installed via ensurepip"
    elif command -v apt-get &>/dev/null; then
        echo "Installing pip via apt-get..."
        sudo apt-get update -qq && sudo apt-get install -y -qq python3-pip
    elif command -v yum &>/dev/null; then
        echo "Installing pip via yum..."
        sudo yum install -y python3-pip
    elif command -v dnf &>/dev/null; then
        echo "Installing pip via dnf..."
        sudo dnf install -y python3-pip
    else
        echo "ERROR: pip is not available and could not be auto-installed."
        echo "Install pip manually: https://pip.pypa.io/en/stable/installation/"
        exit 1
    fi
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
if grep -q 'your-zhipu-api-key-here' "$ENV_FILE" 2>/dev/null || ! grep -q 'ZHIPU_API_KEY=.' "$ENV_FILE" 2>/dev/null; then
    echo ""
    echo "WARNING: ZHIPU_API_KEY is not set in .env"
    echo "You must set it before running the benchmark."
    echo "  $EDITOR $ENV_FILE"
else
    echo "OK: ZHIPU_API_KEY is set"
fi

echo ""
echo "=== Setup complete ==="
echo "Next: Run 02_start_services.sh to start Mem0 + Qdrant"
