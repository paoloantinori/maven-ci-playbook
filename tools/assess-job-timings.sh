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
#                Samples the N most recent COMPLETED (success or failure) runs
#                of the workflow and prints per-job mean/min/max/stddev across
#                the runs where that job actually executed.
#
# --runs N means N completed runs, not the N most recent runs of any status:
# the scan widens its listing window until it has N of them (see
# tools/lib/gh-runs.sh). When the history cannot supply N, the run is not
# silently shrunk; the listed, completed and sampled counts are all printed, so
# an N=6 result never arrives dressed as the N=20 that was asked for.
#
# Zero/missing timestamps (job was skipped, cancelled, or still queued) are
# excluded from both modes rather than counted as zero-duration -- a skipped
# job is not a fast job.
#
# Usage:
#   ./assess-job-timings.sh --repo OWNER/NAME --workflow NAME --run RUN_ID
#   ./assess-job-timings.sh --repo OWNER/NAME --workflow NAME --runs N [--branch BRANCH]
#
# Optional: set GH_RUNS_CACHE_DIR to reuse per-run job data across invocations
# (a completed run's jobs are immutable), and GH_RUNS_MAX_LIST to change how far
# back the scan will widen its listing window. See tools/lib/gh-runs.sh.
#
# Requires: gh, python3
set -euo pipefail

# Sourced relative to this script, not to the caller's working directory, so a
# fresh checkout runs as-is with no install step and no PATH assumptions.
TOOLS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/gh-runs.sh
# shellcheck disable=SC1091  # resolved with `shellcheck -x`; harmless without it
source "$TOOLS_DIR/lib/gh-runs.sh"

REPO=""
WORKFLOW=""
RUN_ID=""
RUNS=""
BRANCH=""

# Under `set -u` a bare "$2" on a flag given without a value dies with a raw
# "unbound variable" trace and no usage line. Check first so the user gets an
# actionable error instead of a shell diagnostic.
require_value() {
  if [[ -z "${2:-}" ]]; then
    echo "Error: $1 requires a value." >&2
    exit 1
  fi
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --repo) require_value "$@"; REPO="$2"; shift 2 ;;
    --workflow) require_value "$@"; WORKFLOW="$2"; shift 2 ;;
    --run) require_value "$@"; RUN_ID="$2"; shift 2 ;;
    --runs) require_value "$@"; RUNS="$2"; shift 2 ;;
    --branch) require_value "$@"; BRANCH="$2"; shift 2 ;;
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

# A non-numeric value would otherwise reach gh (--run) or the sampling
# arithmetic (--runs) and fail there with a much less obvious message.
if [[ -n "$RUN_ID" ]] && ! [[ "$RUN_ID" =~ ^[0-9]+$ ]]; then
  echo "Error: --run must be a numeric run id, got: $RUN_ID" >&2
  exit 1
fi

if [[ -n "$RUNS" ]] && { ! [[ "$RUNS" =~ ^[0-9]+$ ]] || [[ "$RUNS" -lt 1 ]]; }; then
  echo "Error: --runs must be a positive integer, got: $RUNS" >&2
  exit 1
fi

# --- Single run mode ---------------------------------------------------
if [[ -n "$RUN_ID" ]]; then
  echo "Job durations for run $RUN_ID ($REPO, workflow=$WORKFLOW):"
  echo ""

  # The Python program below is a quoted heredoc, so bash performs no expansion
  # on it and every value arrives through sys.argv. That also means the program
  # occupies stdin, which is why the rows go through a file rather than a pipe.
  tmpfile=$(mktemp)
  trap 'rm -f "$tmpfile"' EXIT
  gh_runs_job_rows "$REPO" timings "$RUN_ID" >"$tmpfile"

  python3 - "$tmpfile" <<'PY'
import sys
from datetime import datetime

path = sys.argv[1]

rows = []
with open(path) as f:
    for line in f:
        name, started, completed, conclusion = line.rstrip('\n').split('\t')
        s = datetime.fromisoformat(started.replace('Z', '+00:00'))
        e = datetime.fromisoformat(completed.replace('Z', '+00:00'))
        d = (e - s).total_seconds()
        if d <= 0:
            continue
        rows.append((name, d, conclusion))

if not rows:
    # Exit 1, not 0, and to stderr, not stdout. This is the same condition the
    # multi-run path below treats as a data-collection failure (exit 1, stderr):
    # every job lacked a usable start/complete timestamp. Finding no valid
    # timestamps is a true answer about the run, but it is indistinguishable
    # from a collection failure the way an empty gh-pr-list window was, so a
    # caller checking exit status must not get a different answer depending on
    # whether it passed --run or --runs. See TASK-29.
    print('No jobs with valid start/complete timestamps found (all skipped or still running).',
          file=sys.stderr)
    sys.exit(1)

rows.sort(key=lambda r: -r[1])
print(f'{"JOB":<45} {"DURATION":>10} {"CONCLUSION":>12}')
print('-' * 70)
for name, d, conclusion in rows:
    m, s = divmod(int(d), 60)
    print(f'{name[:45]:<45} {m:>6}m{s:02d}s {conclusion:>12}')
print()
total = sum(d for _, d, _ in rows)
m, s = divmod(int(total), 60)
print(f'Sum of job durations (not wall clock, jobs may run in parallel): {m}m{s:02d}s')
PY
  exit 0
fi

# --- Multi-run mode ------------------------------------------------------
echo "Scanning for the $RUNS most recent completed runs of workflow '$WORKFLOW' in $REPO..."
echo ""

gh_runs_collect "$REPO" "$WORKFLOW" "$RUNS" "$BRANCH"

if (( GH_RUNS_SAMPLED == 0 )); then
  echo "No completed runs found for workflow '$WORKFLOW' ($GH_RUNS_LISTED run(s) listed, none with a success or failure conclusion)." >&2
  exit 1
fi

gh_runs_print_scope "$RUNS"
echo ""

tmpfile=$(mktemp)
trap 'rm -f "$tmpfile"' EXIT

gh_runs_collect_jobs "$REPO" timings "$tmpfile"

if [[ ! -s "$tmpfile" ]]; then
  echo "No jobs with valid timestamps found across $GH_RUNS_SAMPLED runs." >&2
  exit 1
fi

python3 - "$tmpfile" <<'PY'
import sys
from collections import defaultdict
from datetime import datetime

durations = defaultdict(list)
with open(sys.argv[1]) as f:
    for line in f:
        parts = line.rstrip('\n').split('\t')
        if len(parts) != 4:
            continue
        name, started, completed, _conclusion = parts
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

print(f'{"JOB":<45} {"N":>4} {"MEAN":>9} {"MIN":>9} {"MAX":>9} {"STDDEV":>9}')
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
PY
