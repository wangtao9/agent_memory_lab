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
