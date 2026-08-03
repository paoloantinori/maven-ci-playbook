#!/usr/bin/env bash
# assess-pr-mix.sh -- Classify merged PRs by which CI path filters they trigger.
#
# Measurement #3 from playbook/01-assess-first.md: before adopting
# affected-module detection, find out what your PRs actually touch. A
# technique that only pays off for PRs outside a "hub" module's dependency
# closure is worthless if that's 0% of your real PR traffic -- you only find
# that out by sampling actual merged PRs against your actual CI path filters,
# not by reading the technique's marketing.
#
# Generalized from Apicurio Registry's scripts/classify-prs.sh. The original
# hardcoded registry module paths; this version reads them from a config file
# so the tool works against any Maven repo's real path-filter definitions
# (copy them out of your dorny/paths-filter block, don't invent new ones).
#
# Usage:
#   ./assess-pr-mix.sh --repo OWNER/NAME --config FILE [--since YYYY-MM-DD] [--until YYYY-MM-DD] [--limit N]
#
# Config file (bash-sourced, see tools/pr-mix-config.example.conf):
#   JAVA_PATTERNS   grep -E regex: paths that trigger your unit-test job(s).
#   CI_PATTERNS     grep -E regex: paths that are CI/workflow config only.
#   HUB_CLOSURE_PATTERNS
#                   grep -E regex: paths in the hub module's (the module
#                   flagged by assess-test-weight.sh) dependency closure --
#                   i.e. the modules whose change forces the hub's tests to
#                   run under whatever affected-module tool you're evaluating.
#
# Classification per PR (mirrors classify-prs.sh's four buckets, generalized):
#   HUB_AFFECTED = touches the hub's dependency closure (hub tests always run)
#   BENEFICIARY  = triggers unit tests but does NOT touch the hub closure
#                  (an affected-module tool could skip the hub's tests here)
#   CI_ONLY      = triggers unit tests only via CI_PATTERNS (workflow files);
#                  most affected-module tools force a full build for these
#   NO_UNIT      = doesn't trigger unit tests at all (docs, UI-only, etc.)
#
# Two further outcomes are reported but not classified, because they are
# absences of data rather than PR classes:
#   DROPPED(api) = `gh pr diff` failed for this PR even after retries
#   EMPTY_DIFF   = the PR reported no changed files
# Both are counted and reported. Silently skipping them would shrink the
# sample without shrinking the confidence of the BENEFICIARY figure below,
# which is exactly the failure this playbook exists to prevent.
#
# The BENEFICIARY count, as a share of total, is the real ceiling for any
# module-level test-skipping technique: it's the only bucket where skipping
# could plausibly happen.
set -euo pipefail

# Above this drop rate the BENEFICIARY figure is printed with an explicit
# warning rather than bare, since it is then a percentage of an unknown
# fraction of the intended window.
DROP_RATE_WARN_PCT=10

REPO=""
CONFIG=""
SINCE="$(date -d '14 days ago' +%Y-%m-%d 2>/dev/null || date -v-14d +%Y-%m-%d)"
UNTIL=""
LIMIT=100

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
    --config) require_value "$@"; CONFIG="$2"; shift 2 ;;
    --since) require_value "$@"; SINCE="$2"; shift 2 ;;
    --until) require_value "$@"; UNTIL="$2"; shift 2 ;;
    --limit) require_value "$@"; LIMIT="$2"; shift 2 ;;
    -h|--help) grep '^#' "$0" | sed 's/^#//'; exit 0 ;;
    *) echo "Unknown argument: $1" >&2; exit 1 ;;
  esac
done

# A non-numeric --limit would reach `gh pr list --limit` and fail there with a
# less obvious message; catch it here alongside the other argument checks.
if ! [[ "$LIMIT" =~ ^[0-9]+$ ]] || [[ "$LIMIT" -lt 1 ]]; then
  echo "Error: --limit must be a positive integer, got: $LIMIT" >&2
  exit 1
fi

if [[ -z "$REPO" || -z "$CONFIG" ]]; then
  echo "Usage: $0 --repo OWNER/NAME --config FILE [--since YYYY-MM-DD] [--until YYYY-MM-DD] [--limit N]" >&2
  exit 1
fi

if [[ ! -f "$CONFIG" ]]; then
  echo "Error: config file not found: $CONFIG" >&2
  exit 1
fi

# shellcheck source=/dev/null
source "$CONFIG"

for var in JAVA_PATTERNS CI_PATTERNS HUB_CLOSURE_PATTERNS; do
  if [[ -z "${!var:-}" ]]; then
    echo "Error: config file must set $var (see tools/pr-mix-config.example.conf)" >&2
    exit 1
  fi
done

UNIT_TRIGGER="$JAVA_PATTERNS|$CI_PATTERNS"

count_hub_affected=0
count_beneficiary=0
count_ci_only=0
count_no_unit=0
total=0
count_listed=0
count_dropped_api=0
count_dropped_empty=0

errfile=$(mktemp)
trap 'rm -f "$errfile"' EXIT

# Fetch one PR's changed-file list, retrying on rate-limit responses.
# Prints the list on stdout; returns non-zero if every attempt failed, so the
# caller can count the PR as dropped rather than treating an API failure as an
# empty diff (a distinction the previous `|| echo ""` erased).
fetch_pr_files() {
  local pr="$1" attempt=1 out
  while (( attempt <= 3 )); do
    if out=$(gh pr diff "$pr" --repo "$REPO" --name-only 2>"$errfile"); then
      printf '%s' "$out"
      return 0
    fi
    # Only a rate-limit response is worth waiting out. Anything else (deleted
    # PR, permissions, malformed diff) will fail identically on retry.
    if ! grep -qiE 'rate limit|429|abuse detection|secondary rate' "$errfile"; then
      return 1
    fi
    sleep $(( attempt * 5 ))
    attempt=$(( attempt + 1 ))
  done
  return 1
}

RANGE="merged:>=$SINCE"
if [[ -n "$UNTIL" ]]; then
  RANGE="merged:${SINCE}..${UNTIL}"
fi

echo "Classifying merged PRs in $REPO (limit=$LIMIT, range=$RANGE)..."
echo ""
printf "%-7s %-15s %s\n" "PR" "CLASS" "TITLE"
printf "%s\n" "--------------------------------------------------------------"

# Process substitution (not a pipe) so the counters below survive the loop --
# a `... | while read` pipe runs the loop body in a subshell and every
# increment to count_* is lost the moment the loop exits.
while IFS=$'\t' read -r pr title; do
  count_listed=$((count_listed + 1))

  if ! files=$(fetch_pr_files "$pr"); then
    count_dropped_api=$((count_dropped_api + 1))
    printf "%-7s %-15s %s\n" "#$pr" "DROPPED(api)" "${title:0:60}"
    continue
  fi
  if [[ -z "$files" ]]; then
    count_dropped_empty=$((count_dropped_empty + 1))
    printf "%-7s %-15s %s\n" "#$pr" "EMPTY_DIFF" "${title:0:60}"
    continue
  fi

  triggers_unit=$(echo "$files" | grep -qE "$UNIT_TRIGGER" && echo true || echo false)
  touches_java=$(echo "$files" | grep -qE "$JAVA_PATTERNS" && echo true || echo false)
  touches_hub_closure=$(echo "$files" | grep -qE "$HUB_CLOSURE_PATTERNS" && echo true || echo false)

  if [[ "$triggers_unit" == "false" ]]; then
    class="NO_UNIT"
    count_no_unit=$((count_no_unit + 1))
  elif [[ "$touches_hub_closure" == "true" ]]; then
    class="HUB_AFFECTED"
    count_hub_affected=$((count_hub_affected + 1))
  elif [[ "$touches_java" == "true" ]]; then
    class="BENEFICIARY"
    count_beneficiary=$((count_beneficiary + 1))
  else
    # Unit trigger fired only via CI_PATTERNS (e.g. .github/workflows/**):
    # most affected-module tools disable themselves on build-config changes
    # and fall back to a full build, so there's no skip benefit here either.
    class="CI_ONLY"
    count_ci_only=$((count_ci_only + 1))
  fi

  total=$((total + 1))
  printf "%-7s %-15s %s\n" "#$pr" "$class" "${title:0:60}"
done < <(gh pr list --repo "$REPO" --state merged --limit "$LIMIT" --search "$RANGE" --json number,title --jq '.[] | "\(.number)\t\(.title)"')

count_unit=$((count_hub_affected + count_beneficiary + count_ci_only))
count_dropped=$((count_dropped_api + count_dropped_empty))
drop_rate=$(awk -v d="$count_dropped" -v l="$count_listed" \
  'BEGIN { printf "%.1f", (l > 0) ? (d * 100.0 / l) : 0 }')

echo ""
echo "=== Summary ==="
echo "PRs listed:         $count_listed"
echo "PRs classified:     $total"
if [[ "$count_dropped" -gt 0 ]]; then
  echo "PRs dropped:        $count_dropped (${drop_rate}% of listed)"
  echo "  api failure:      $count_dropped_api (gh pr diff failed after retries)"
  echo "  empty diff:       $count_dropped_empty (PR reported no changed files)"
fi
if [[ "$total" -gt 0 ]]; then
  echo "Triggers unit tests: $count_unit ($(( count_unit * 100 / total ))%)"
  echo "  Hub-affected:  $count_hub_affected (hub's dependency closure touched, its tests always run)"
  echo "  Beneficiary:   $count_beneficiary (java change outside hub closure: a skip tool could help here)"
  echo "  CI-only:       $count_ci_only (workflow files only: most skip tools fall back to full build)"
  echo "No unit trigger:   $count_no_unit (UI, docs, etc.)"
  echo ""
  if [[ "$(awk -v r="$drop_rate" -v w="$DROP_RATE_WARN_PCT" 'BEGIN { print (r > w) ? "warn" : "ok" }')" == "warn" ]]; then
    echo "!! ${drop_rate}% of listed PRs were dropped (threshold: ${DROP_RATE_WARN_PCT}%). The figure below is a"
    echo "!! share of the PRs that could be classified ($total), not of the $count_listed listed in the"
    echo "!! requested window. Re-run once the dropped PRs can be fetched before treating it as a ceiling."
    echo ""
  fi
  echo "Beneficiary share of classified: $(( count_beneficiary * 100 / total ))% -- this is the ceiling for"
  echo "module-level test-skipping techniques on this sample. Compare against the technique's"
  echo "implementation/maintenance cost before adopting."
else
  if [[ "$count_listed" -gt 0 ]]; then
    echo "No PRs could be classified: all $count_listed listed PRs were dropped. This is a data-collection"
    echo "failure, not a finding about the repo -- do not read it as a zero beneficiary share."
  else
    echo "No PRs found in range."
  fi
fi
