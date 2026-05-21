# Mem0 LOCOMO Benchmark Reproduction Design

## Goal

Reproduce the LOCOMO benchmark results claimed in the mem0 README (91.6% overall) using the new `memory-benchmarks` framework with OSS local deployment.

## Scope

- Benchmark: LOCOMO only (10 conversations, 1540 evaluated questions excluding adversarial category 5)
- Framework: `memory-benchmarks` repo (the one linked from mem0 README)
- Deployment: OSS mode (Docker Compose: Mem0 server + Qdrant)
- Models: OpenAI defaults (extraction: gpt-4o-mini, embedding: text-embedding-3-small, answerer: gpt-4o, judge: gpt-4o)
- Metric: LLM Judge accuracy (percentage of questions scored correct, i.e. >= 0.5)

## Official Baseline (to compare against)

From memory-benchmarks README, Mem0 Platform v3 results on LOCOMO:

| Category     | Accuracy |
|-------------|----------|
| single-hop  | 91.2%    |
| multi-hop   | 91.3%    |
| open-domain | 72.7%    |
| temporal    | 92.0%    |
| Overall top-200 | 92.5% |

Note: The mem0 main README reports 91.6% overall; the memory-benchmarks README reports 92.5%. These may differ due to OSS vs Platform or different run parameters. We will compare against both.

## Project Structure

```
agent_memory_lab/
├── README.md                    # Project overview + usage guide
├── .env.example                 # Environment variable template
├── .gitignore
├── scripts/
│   ├── 01_setup_env.sh          # Clone repo, install Python deps
│   ├── 02_start_services.sh     # Docker Compose up, health check
│   ├── 03_run_locomo.sh         # Run LOCOMO benchmark
│   └── 04_collect_results.sh    # Parse results, compare with official
├── configs/
│   └── local_oss.yaml           # Mem0 OSS config (if customization needed)
└── results/                     # Output directory (gitignored)
```

## Script Details

### 01_setup_env.sh

Responsibilities:
- Check prerequisites: Docker, Docker Compose v2, Python 3.10+, pip
- Clone `memory-benchmarks` repo into `./vendor/memory-benchmarks`
- Install Python dependencies from the repo's `requirements.txt`
- Create `.env` from `.env.example` if not present, warn user to fill `OPENAI_API_KEY`
- Validate that all tools are available and versions are sufficient

Error handling:
- `set -euo pipefail`
- Missing tool: print install instructions and exit
- Clone failure: clean up partial clone and exit
- Missing API key in `.env`: warn but don't block (user may set it later)

### 02_start_services.sh

Responsibilities:
- Check that `01_setup_env.sh` has been run (verify `./vendor/memory-benchmarks` exists)
- Check that `.env` has `OPENAI_API_KEY` set
- Run `docker compose up -d` in the vendor directory
- Poll `http://localhost:8888/v1/health` every 5s, up to 3 minutes
- Print service status and next-step instructions on success
- On timeout: print docker logs and exit with error

### 03_run_locomo.sh

Responsibilities:
- Verify services are running (health check)
- Verify `OPENAI_API_KEY` is set
- Run the LOCOMO benchmark:
  ```
  python -m benchmarks.locomo.run \
    --project-name locomo-oss-repro \
    --backend oss \
    --answerer-model gpt-4o \
    --judge-model gpt-4o \
    --top-k 200 \
    --top-k-cutoffs 10,20,50,200
  ```
- LOCOMO dataset is auto-downloaded by the framework from `https://raw.githubusercontent.com/snap-research/locomo/main/data/locomo10.json`
- Copy/symlink results to `./results/` directory
- Support `--resume` flag to continue interrupted runs
- Estimate and display progress info

### 04_collect_results.sh

Responsibilities:
- Find the latest result JSON in `./results/`
- Parse per-category and overall accuracy
- Print comparison table against official baseline
- Highlight significant deviations (>5% delta)
- Exit with code 0 if overall accuracy is within reasonable range, 1 otherwise

Output format:
```
=== LOCOMO Benchmark Results ===

Category         | Our Result | Official (Platform v3) | Delta
-----------------|-----------|----------------------|------
single-hop       | xx.x%     | 91.2%                | ±x.x%
multi-hop        | xx.x%     | 91.3%                | ±x.x%
open-domain      | xx.x%     | 72.7%                | ±x.x%
temporal         | xx.x%     | 92.0%                | ±x.x%
Overall (top200) | xx.x%     | 92.5%                | ±x.x%
```

## Configuration

### .env.example

```
OPENAI_API_KEY=sk-your-key-here
```

### configs/local_oss.yaml

Reserved for customizing Mem0 OSS model configuration if needed. The default framework config uses:
- Extraction model: gpt-4o-mini
- Embedding model: text-embedding-3-small

If the framework's default config works, this file may remain unused.

## Key Technical Details

### LOCOMO Dataset

- Source: https://github.com/snap-research/locomo
- File: `data/locomo10.json` (auto-downloaded)
- 10 conversations, each with multiple sessions spanning weeks
- 1986 total questions, 1540 evaluated (category 5 adversarial excluded)
- Categories: single-hop (841), multi-hop (282), temporal (321), open-domain (96), adversarial (446, excluded)

### Evaluation Pipeline

Three stages in the framework:
1. **Ingest**: Parse conversations into memories via Mem0 API
2. **Search**: For each question, retrieve top-k memories, generate answer with LLM
3. **Evaluate**: LLM judge scores each answer as CORRECT/WRONG

### Expected Costs

- LOCOMO with 1540 questions, each requiring: memory retrieval + answer generation + judge evaluation
- Estimated: ~$15-30 in OpenAI API costs (gpt-4o for answerer/judge, gpt-4o-mini for extraction)
- Runtime: ~1-3 hours depending on API rate limits

## Risks and Mitigations

| Risk | Mitigation |
|------|-----------|
| Docker not available | Pre-check in 01_setup_env.sh with install instructions |
| OpenAI API rate limits | Framework has built-in rate limiting; add retry guidance in README |
| Results differ from official | OSS vs Platform differences expected; document expected variance |
| Long runtime / interruption | Support `--resume` flag; checkpoint support in framework |
| Framework API changes | Pin to a specific commit/tag in the clone step |
