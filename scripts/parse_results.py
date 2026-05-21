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
