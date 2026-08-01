#!/usr/bin/env bash
# assess-job-timings.sh -- Per-job CI durations, with variance across runs.
#
# Measurement #4 from playbook/01-assess-first.md: a single CI run's timing
# is not a baseline, it's one sample from a noisy distribution (runner
# variance, shared-runner contention, cold vs warm caches). Take N runs
# before deciding an optimization helped or hurt -- see the Scalpel case
# study, where an N=1 timing table looked like a 3.6% win that vanished
# inside the +/-30s noise floor once more runs were sampled.
#
# Two modes:
#   Single run:  --repo OWNER/NAME --workflow NAME --run RUN_ID
#                Prints each job's duration for that one run.
#   Multi-run:   --repo OWNER/NAME --workflow NAME --runs N
#                Scans the N latest completed runs of the workflow and
#                prints per-job mean/min/max/stddev across the runs where
#                that job actually executed.
#
# Zero/missing timestamps (job was skipped, cancelled, or still queued) are
# excluded from both modes rather than counted as zero-duration -- a skipped
# job is not a fast job.
#
# Usage:
#   ./assess-job-timings.sh --repo OWNER/NAME --workflow NAME --run RUN_ID
#   ./assess-job-timings.sh --repo OWNER/NAME --workflow NAME --runs N [--branch BRANCH]
#
# Requires: gh, jq, python3
set -euo pipefail

REPO=""
WORKFLOW=""
RUN_ID=""
RUNS=""
BRANCH=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --repo) REPO="$2"; shift 2 ;;
    --workflow) WORKFLOW="$2"; shift 2 ;;
    --run) RUN_ID="$2"; shift 2 ;;
    --runs) RUNS="$2"; shift 2 ;;
    --branch) BRANCH="$2"; shift 2 ;;
    -h|--help) grep '^#' "$0" | sed 's/^#//'; exit 0 ;;
    *) echo "Unknown argument: $1" >&2; exit 1 ;;
  esac
done

if [[ -z "$REPO" || -z "$WORKFLOW" ]]; then
  echo "Usage: $0 --repo OWNER/NAME --workflow NAME (--run RUN_ID | --runs N) [--branch BRANCH]" >&2
  exit 1
fi

if [[ -z "$RUN_ID" && -z "$RUNS" ]]; then
  echo "Error: specify either --run RUN_ID (single run) or --runs N (multi-run)" >&2
  exit 1
fi

# --- Single run mode ---------------------------------------------------
if [[ -n "$RUN_ID" ]]; then
  echo "Job durations for run $RUN_ID ($REPO, workflow=$WORKFLOW):"
  echo ""
  gh run view "$RUN_ID" --repo "$REPO" --json jobs \
    --jq '.jobs[] | select(.startedAt != null and .completedAt != null and .startedAt != "0001-01-01T00:00:00Z") | [.name, .startedAt, .completedAt, .conclusion] | @tsv' \
  | python3 -c "
import sys
from datetime import datetime

rows = []
for line in sys.stdin:
    name, started, completed, conclusion = line.rstrip('\n').split('\t')
    s = datetime.fromisoformat(started.replace('Z', '+00:00'))
    e = datetime.fromisoformat(completed.replace('Z', '+00:00'))
    d = (e - s).total_seconds()
    if d <= 0:
        continue
    rows.append((name, d, conclusion))

if not rows:
    print('No jobs with valid start/complete timestamps found (all skipped or still running).')
    sys.exit(0)

rows.sort(key=lambda r: -r[1])
print(f'{\"JOB\":<45} {\"DURATION\":>10} {\"CONCLUSION\":>12}')
print('-' * 70)
for name, d, conclusion in rows:
    m, s = divmod(int(d), 60)
    print(f'{name[:45]:<45} {m:>6}m{s:02d}s {conclusion:>12}')
print()
total = sum(d for _, d, _ in rows)
m, s = divmod(int(total), 60)
print(f'Sum of job durations (not wall clock, jobs may run in parallel): {m}m{s:02d}s')
"
  exit 0
fi

# --- Multi-run mode ------------------------------------------------------
echo "Scanning last $RUNS completed runs of workflow '$WORKFLOW' in $REPO..."
echo ""

JQ_FILTER='.[] | select(.conclusion == "success" or .conclusion == "failure") | .databaseId'
if [[ -n "$BRANCH" ]]; then
  RUN_IDS=$(gh run list --repo "$REPO" --workflow "$WORKFLOW" --branch "$BRANCH" --limit "$RUNS" --json databaseId,conclusion --jq "$JQ_FILTER")
else
  RUN_IDS=$(gh run list --repo "$REPO" --workflow "$WORKFLOW" --limit "$RUNS" --json databaseId,conclusion --jq "$JQ_FILTER")
fi

if [[ -z "$RUN_IDS" ]]; then
  echo "No completed runs found for workflow '$WORKFLOW'." >&2
  exit 1
fi

tmpfile=$(mktemp)
trap 'rm -f "$tmpfile"' EXIT

run_count=0
for run_id in $RUN_IDS; do
  run_count=$((run_count + 1))
  gh run view "$run_id" --repo "$REPO" --json jobs \
    --jq '.jobs[] | select(.startedAt != null and .completedAt != null and .startedAt != "0001-01-01T00:00:00Z") | [.name, .startedAt, .completedAt] | @tsv' \
    2>/dev/null >> "$tmpfile" || true
done

if [[ ! -s "$tmpfile" ]]; then
  echo "No jobs with valid timestamps found across $run_count runs." >&2
  exit 1
fi

echo "Runs scanned: $run_count"
echo ""

python3 -c "
import sys
from collections import defaultdict
from datetime import datetime

durations = defaultdict(list)
with open('$tmpfile') as f:
    for line in f:
        parts = line.rstrip('\n').split('\t')
        if len(parts) != 3:
            continue
        name, started, completed = parts
        try:
            s = datetime.fromisoformat(started.replace('Z', '+00:00'))
            e = datetime.fromisoformat(completed.replace('Z', '+00:00'))
        except ValueError:
            continue
        d = (e - s).total_seconds()
        if d <= 0:
            continue
        durations[name].append(d)

def fmt(secs):
    m, s = divmod(int(round(secs)), 60)
    return f'{m}m{s:02d}s'

print(f'{\"JOB\":<45} {\"N\":>4} {\"MEAN\":>9} {\"MIN\":>9} {\"MAX\":>9} {\"STDDEV\":>9}')
print('-' * 90)
for name in sorted(durations, key=lambda n: -sum(durations[n]) / len(durations[n])):
    vals = durations[name]
    n = len(vals)
    mean = sum(vals) / n
    stddev = (sum((v - mean) ** 2 for v in vals) / n) ** 0.5
    print(f'{name[:45]:<45} {n:>4} {fmt(mean):>9} {fmt(min(vals)):>9} {fmt(max(vals)):>9} {fmt(stddev):>9}')

print()
print('A job whose stddev is a large fraction of its mean is not safe to judge from a single')
print('run (see playbook/01-assess-first.md, measurement #4). Re-run any before/after comparison')
print('across enough samples that the delta clears the stddev, not just clears zero.')
"
