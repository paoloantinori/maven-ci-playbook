#!/usr/bin/env bash
# @help
# assess-experiment-accuracy.sh -- Control-vs-shadow job conclusion agreement.
#
# The accuracy half of an affected-module CI experiment, as described in
# playbook/03-experiments.md. A control group of jobs runs the full build
# while a shadow group runs the candidate optimization in parallel; this tool
# reads existing GitHub Actions run history and compares the two groups'
# conclusions to catch false negatives and noise.
#
# Generalized from Apicurio Registry's scripts/scalpel-accuracy-check.sh, which
# hardcoded the "Verify" vs "Verify (Scalpel)" job-name convention. This version
# takes the control and shadow name patterns as arguments so it works against any
# repo running a control/shadow experiment (per playbook/03-experiments.md).
#
# No new CI compute: reads existing GitHub Actions run history only.
#
# Three buckets per paired (control_conclusion, shadow_conclusion):
#   MATCH           both success, or both failure -- the technique agreed
#   FALSE_NEGATIVE  shadow success AND control failure -- the technique let a
#                   real failure through. Disqualifying on its own (playbook
#                   kill criteria, "Nonzero false negatives").
#   NOISE           shadow failure AND control success -- the technique
#                   introduced its own failure. Root-cause it, don't average it
#                   (see the case study's "Full-lifetime noise tally", where a
#                   46% noise rate was one fixable reactor-ordering bug).
#
# Jobs with conclusion "skipped", "cancelled", or null are excluded -- a skipped
# job proves nothing either way, mirroring the sibling assess-job-timings.sh's
# stance that a skipped job is not a fast job (and here, not a pass either).
#
# Join key for pairing control and shadow jobs WITHIN a run: the job name with
# the matched pattern's substring removed. For a control job whose name starts
# with something the --control-pattern matches, that leading substring is
# stripped; the same strip is applied to shadow jobs with --shadow-pattern.
# Whatever remains (after trimming leading "/ " separators) is the key. E.g.
# control "Unit Tests / app (1)" and shadow "Unit Tests (Scalpel) / app (1)"
# both reduce to "app (1)" and are paired. Jobs that match neither pattern are
# skipped; a well-behaved setup has every job match exactly one.
#
# Usage:
#   ./assess-experiment-accuracy.sh --repo OWNER/NAME --workflow NAME \
#       --control-pattern REGEX --shadow-pattern REGEX \
#       [--runs N] [--branch BRANCH] [--json]
#
# --json          emit the aggregate's data as JSON on stdout instead of the
#                 human table, for callers that parse the output. Same fields,
#                 same numbers, same source of truth: {runs_sampled,
#                 runs_with_pairs, runs_skipped, total_pairs, match,
#                 false_negative, noise, false_negative_rate_pct,
#                 noise_rate_pct, warnings:[...]}. The rates are percentages
#                 (0.0-100.0) matching the table's "%", or null when there are
#                 no pairs (the table's "rates undefined" branch). Emitted with
#                 python3's json.dumps -- this tool is python-embedded, so jq is
#                 not shelled out to for emission.
#
# Patterns are Python regex (not glob), matched as a leading prefix of the job
# name; the remainder is the join key. Escape regex metacharacters in the label:
# a shadow group literally named "Unit Tests (Scalpel)" needs the pattern
# 'Unit Tests \(Scalpel\) /' (the parens escaped), not 'Unit Tests (Scalpel) /'.
# The patterns should match disjoint sets of jobs; overlap is detected and warned.
#
# --runs N (default 20) means N completed (success or failure) runs, not the N
# most recent runs of any status: the scan widens its listing window until it
# has N of them (see tools/lib/gh-runs.sh, shared with assess-job-timings.sh so
# both tools sample identically). When the history cannot supply N, the listed,
# completed and sampled counts are all printed rather than the sample quietly
# shrinking, since "zero false negatives" is a claim about N.
#
# Optional: set GH_RUNS_CACHE_DIR to reuse per-run job data across invocations
# (a completed run's jobs are immutable), and GH_RUNS_MAX_LIST to change how far
# back the scan will widen its listing window. See tools/lib/gh-runs.sh.
#
# Requires: gh, python3
# @end
set -euo pipefail

# Sourced relative to this script, not to the caller's working directory, so a
# fresh checkout runs as-is with no install step and no PATH assumptions.
TOOLS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/gh-runs.sh
# shellcheck disable=SC1091  # resolved with `shellcheck -x`; harmless without it
source "$TOOLS_DIR/lib/gh-runs.sh"

REPO=""
WORKFLOW=""
CONTROL_PATTERN=""
SHADOW_PATTERN=""
RUNS=20
BRANCH=""
JSON=0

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
    --control-pattern) require_value "$@"; CONTROL_PATTERN="$2"; shift 2 ;;
    --shadow-pattern) require_value "$@"; SHADOW_PATTERN="$2"; shift 2 ;;
    --runs) require_value "$@"; RUNS="$2"; shift 2 ;;
    --branch) require_value "$@"; BRANCH="$2"; shift 2 ;;
    --json) JSON=1; shift ;;
    -h|--help)
      # Print only the @help..@end block, not every column-0 comment: the file
      # carries maintainer rationale (sampling invariants, overlap-detection
      # tradeoffs, the python heredoc mechanics) that is valuable in place but
      # is not user help. The sentinels delimit what a reader typing -h needs;
      # everything else stays where it is.
      sed -n '/^# @help$/,/^# @end$/{/^# @/d;s/^# \?//;p}' "$0"
      exit 0
      ;;
    *) echo "Unknown argument: $1" >&2; exit 1 ;;
  esac
done

if [[ -z "$REPO" || -z "$WORKFLOW" || -z "$CONTROL_PATTERN" || -z "$SHADOW_PATTERN" ]]; then
  echo "Usage: $0 --repo OWNER/NAME --workflow NAME --control-pattern REGEX --shadow-pattern REGEX [--runs N] [--branch BRANCH] [--json]" >&2
  exit 1
fi

# A non-numeric --runs would otherwise reach the sampling arithmetic and fail
# there with a much less obvious message.
if ! [[ "$RUNS" =~ ^[0-9]+$ ]] || [[ "$RUNS" -lt 1 ]]; then
  echo "Error: --runs must be a positive integer, got: $RUNS" >&2
  exit 1
fi

# --- Sample run ids (completed: success or failure) -----------------------
# The scan-progress banners and the per-run table are human output: --json emits
# only the aggregate as JSON on stdout, so they are suppressed in that mode. The
# genuine-failure echoes below (no runs, no job data) go to stderr and exit
# non-zero in both modes, since a data-collection failure is not a successfully
# computed empty result.
if [[ "$JSON" == "0" ]]; then
  echo "Scanning for the $RUNS most recent completed runs of workflow '$WORKFLOW' in $REPO..."
  echo "  control pattern: $CONTROL_PATTERN"
  echo "  shadow pattern:  $SHADOW_PATTERN"
  echo ""
fi

gh_runs_collect "$REPO" "$WORKFLOW" "$RUNS" "$BRANCH"

if (( GH_RUNS_SAMPLED == 0 )); then
  echo "No completed runs found for workflow '$WORKFLOW' ($GH_RUNS_LISTED run(s) listed, none with a success or failure conclusion)." >&2
  exit 1
fi

if [[ "$JSON" == "0" ]]; then
  gh_runs_print_scope "$RUNS"
  echo ""
fi

# One TSV row per job: run_id <TAB> name <TAB> conclusion
tmpfile=$(mktemp)
trap 'rm -f "$tmpfile"' EXIT

gh_runs_collect_jobs "$REPO" conclusions "$tmpfile"

if [[ ! -s "$tmpfile" ]]; then
  echo "No job data collected across $GH_RUNS_SAMPLED runs (gh failures on every run?)." >&2
  exit 1
fi

# The quoted heredoc below means $GH_RUNS_SAMPLED is NOT expanded by bash, so it
# is passed as an explicit arg. The sampled run ids are passed too, so python can
# count runs whose jobs matched neither pattern (or where gh failed) as
# "skipped (no pairs)" even though they never appear as a key in control/shadow.
# $JSON is passed as a final arg so python can emit json.dumps instead of the
# human table; the heredoc is quoted so it cannot expand inside.
python3 - "$tmpfile" "$CONTROL_PATTERN" "$SHADOW_PATTERN" "${GH_RUNS_IDS[*]}" "$GH_RUNS_SAMPLED" "$JSON" <<'PY'
import json
import re
import sys
from collections import defaultdict

path, ctrl_pat, shdw_pat, all_run_ids, runs_sampled, json_mode = sys.argv[1:7]
runs_sampled = int(runs_sampled)
json_mode = json_mode == "1"
run_universe = all_run_ids.split()
ctrl_re = re.compile(ctrl_pat)
shdw_re = re.compile(shdw_pat)

# control[run_id][key] = conclusion ; shadow[run_id][key] = conclusion.
# Two separate dicts (not one dict tagged by group) because a control job and
# a shadow job reduce to the SAME key within a run -- a single dict would let
# the second write clobber the first, destroying the pair.
control = defaultdict(dict)
shadow = defaultdict(dict)

def make_key(name, m):
    # The join key is the job name with its leading group-label prefix removed,
    # so control "Unit Tests / app (1)" and shadow "Unit Tests (Scalpel) / app (1)"
    # both reduce to "app (1)". Patterns are expected to match a leading label;
    # a match that is not anchored at the start leaves the job unpaired (returns
    # None) rather than doing a fuzzy mid-string strip that could produce a
    # degenerate key silently.
    if m.start() != 0:
        return None
    return name[m.end():].lstrip("/ ").strip()

# Only success/failure conclusions classify a pair. Any other conclusion
# (skipped, cancelled, neutral, timed_out, ...) proves nothing about accuracy,
# so the job is ignored rather than counted -- mirroring assess-job-timings.sh's
# stance that a skipped job is not a fast job (and here, not a pass either).
#
# Invariant checks (a silent wrong number is worse than a crash for an accuracy
# tool, so these warn loudly instead of corrupting the count):
#   - a job matching BOTH patterns means the patterns overlap (e.g. a control
#     pattern that is a prefix of the shadow names); the job is skipped with a
#     warning rather than silently filed under whichever pattern matched first,
#   - two jobs in the SAME group reducing to the SAME key (a duplicate matrix
#     shard, or an overly broad pattern) would otherwise let the second write
#     clobber the first -- which can flip a FALSE_NEGATIVE into a MATCH -- so a
#   collision is reported and the conflicting pair is dropped from the count.
warnings = []
with open(path) as f:
    for line in f:
        parts = line.rstrip("\n").split("\t")
        if len(parts) != 3:
            continue
        run_id, name, conclusion = parts
        if conclusion not in ("success", "failure"):
            continue
        # Find which group(s) the name belongs to and the key each yields.
        matched = []  # list of (group_label, key)
        for label, regex in (("control", ctrl_re), ("shadow", shdw_re)):
            m = regex.search(name)
            if m:
                key = make_key(name, m)
                if key is not None:
                    matched.append((label, key))
        if not matched:
            continue  # matches neither pattern (or only at a non-leading spot)
        if len(matched) > 1:
            # Overlapping patterns: the name matched both control and shadow.
            # Filing it under either silently would distort the count; skip it
            # and warn so the user can disambiguate the patterns.
            keys = ", ".join(f"{lbl}: {k!r}" for lbl, k in matched)
            warnings.append(
                f"run {run_id}: job {name!r} matched both control and shadow "
                f"patterns ({keys}); skipping it. Make --control-pattern and "
                f"--shadow-pattern disjoint."
            )
            continue
        label, key = matched[0]
        bucket = control if label == "control" else shadow
        if key in bucket[run_id] and bucket[run_id][key] != conclusion:
            warnings.append(
                f"run {run_id}: two {label} jobs reduce to the same key {key!r} "
                f"with conflicting conclusions ({bucket[run_id][key]} then "
                f"{conclusion}); dropping the pair so it isn't silently "
                f"flattened into one. Check for duplicate shard names or "
                f"narrow --{label.replace('_', '-')}-pattern."
            )
            bucket[run_id][key] = None  # mark conflicted; excluded from pairs
        elif key not in bucket[run_id]:
            bucket[run_id][key] = conclusion

if warnings and not json_mode:
    print(f"(! {len(warnings)} invariant warning(s) -- counts below exclude the affected pairs)")
    for w in warnings:
        print(f"  - {w}")
    print()

if not json_mode:
    print(f'{"RUN":<12} {"PAIRS":>6} {"MATCH":>7} {"FALSE_NEG":>10} {"NOISE":>7}')
    print("-" * 48)

tot_match = 0
tot_false_neg = 0
tot_noise = 0
tot_pairs = 0
runs_with_pairs = 0
runs_skipped = 0

# Iterate over the full universe of run ids the bash loop touched, not just
# the ones that produced a matching job. A run whose jobs all matched neither
# pattern (or where gh failed) still counts as "sampled" and "skipped (no
# pairs)". gh run list returns each databaseId once, so no dedup is needed.
for run_id in run_universe:
    # Pair control and shadow jobs that reduced to the same key within this run.
    # A key present in only one group is unpaired and not counted. A key marked
    # None in either group was conflicted (collision warning above) and is also
    # excluded so it is never silently flattened into a pair.
    cgroup = control.get(run_id, {})
    sgroup = shadow.get(run_id, {})
    paired_keys = {
        k for k in (cgroup.keys() & sgroup.keys())
        if cgroup[k] is not None and sgroup[k] is not None
    }

    # The four cells of (control, shadow) over {success, failure}. Both
    # conclusions are guaranteed in {success, failure} by the allow-list above,
    # so every pair lands in one cell -- no silent fallthrough.
    buckets = {
        ("success", "success"): "match",
        ("failure", "failure"): "match",
        ("failure", "success"): "false_neg",
        ("success", "failure"): "noise",
    }
    counts = {"match": 0, "false_neg": 0, "noise": 0}
    for k in paired_keys:
        kind = buckets[(cgroup[k], sgroup[k])]
        counts[kind] += 1

    match = counts["match"]
    false_neg = counts["false_neg"]
    noise = counts["noise"]

    npairs = match + false_neg + noise
    if npairs == 0:
        runs_skipped += 1
        if not json_mode:
            print(f'{run_id:<12} {"0":>6}   (no control/shadow pairs detected)')
        continue
    runs_with_pairs += 1
    tot_match += match
    tot_false_neg += false_neg
    tot_noise += noise
    tot_pairs += npairs
    if not json_mode:
        print(f'{run_id:<12} {npairs:>6} {match:>7} {false_neg:>10} {noise:>7}')

# --json emits the aggregate's data, for callers that parse the output (the
# assessment skill's agents). It shares the loop's accumulated totals and the
# same rate formula the human aggregate prints, so the two outputs cannot
# disagree on a number. Built with json.dumps natively -- this tool is already
# python-embedded, so jq is not shelled out to for emission. The rates are
# percentages (0.0-100.0) matching the table's "%", or null when tot_pairs is 0,
# mirroring the human "rates undefined" branch below.
if json_mode:
    if tot_pairs > 0:
        fn_rate = round(tot_false_neg * 100.0 / tot_pairs, 1)
        noise_rate = round(tot_noise * 100.0 / tot_pairs, 1)
    else:
        fn_rate = None
        noise_rate = None
    print(json.dumps({
        "runs_sampled": runs_sampled,
        "runs_with_pairs": runs_with_pairs,
        "runs_skipped": runs_skipped,
        "total_pairs": tot_pairs,
        "match": tot_match,
        "false_negative": tot_false_neg,
        "noise": tot_noise,
        "false_negative_rate_pct": fn_rate,
        "noise_rate_pct": noise_rate,
        "warnings": warnings,
    }))
    sys.exit(0)

print("")
print("=== Aggregate ===")
print(f"Runs sampled:         {runs_sampled}")
print(f"  with pairs:         {runs_with_pairs}")
print(f"  skipped (no pairs): {runs_skipped}")
print(f"Total pairs:          {tot_pairs}")
print(f"  MATCH:              {tot_match}")
print(f"  FALSE_NEGATIVE:     {tot_false_neg}")
print(f"  NOISE:              {tot_noise}")
if tot_pairs > 0:
    fn_rate = tot_false_neg * 100.0 / tot_pairs
    noise_rate = tot_noise * 100.0 / tot_pairs
    print(f"  false-negative rate: {fn_rate:.1f}%")
    print(f"  noise rate:          {noise_rate:.1f}%")
else:
    print("  (no pairs: rates undefined)")
print("")
if tot_pairs == 0:
    print("No control/shadow pairs detected across any run. The patterns may not")
    print("match this workflow's job names; inspect a run's jobs with")
    print("`gh run view <id> --json jobs --jq '.jobs[].name'` and adjust")
    print("--control-pattern / --shadow-pattern. (The scan itself succeeded.)")
else:
    if tot_false_neg > 0:
        print(f"FALSE_NEGATIVE is nonzero ({tot_false_neg}): disqualifying per")
        print("playbook/03-experiments.md kill criteria ('Nonzero false negatives').")
        print("Accuracy is not negotiable against a timing win; stop and investigate")
        print("each case before promoting the shadow group.")
    else:
        print("FALSE_NEGATIVE is zero: accuracy holds on this sample. Before declaring")
        print("victory, confirm the sample size is meaningful (playbook/03-experiments.md:")
        print("'zero false negatives across a meaningful N').")
    if tot_noise > 0:
        print("")
        print(f"NOISE is nonzero ({tot_noise}, {tot_noise*100.0/tot_pairs:.1f}%).")
        print("Root-cause it, don't average it: the case study's 'Full-lifetime noise")
        print("tally' found a 46% noise rate was one fixable reactor-ordering bug (see")
        print("case-studies/scalpel-affected-modules.md). A noise percentage without a")
        print("mechanism is an open question, not a result.")
PY
