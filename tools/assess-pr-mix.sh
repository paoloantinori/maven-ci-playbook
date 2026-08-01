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
# The BENEFICIARY count, as a share of total, is the real ceiling for any
# module-level test-skipping technique: it's the only bucket where skipping
# could plausibly happen.
set -euo pipefail

REPO=""
CONFIG=""
SINCE="$(date -d '14 days ago' +%Y-%m-%d 2>/dev/null || date -v-14d +%Y-%m-%d)"
UNTIL=""
LIMIT=100

while [[ $# -gt 0 ]]; do
  case "$1" in
    --repo) REPO="$2"; shift 2 ;;
    --config) CONFIG="$2"; shift 2 ;;
    --since) SINCE="$2"; shift 2 ;;
    --until) UNTIL="$2"; shift 2 ;;
    --limit) LIMIT="$2"; shift 2 ;;
    -h|--help) grep '^#' "$0" | sed 's/^#//'; exit 0 ;;
    *) echo "Unknown argument: $1" >&2; exit 1 ;;
  esac
done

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
  files=$(gh pr diff "$pr" --repo "$REPO" --name-only 2>/dev/null || echo "")
  if [[ -z "$files" ]]; then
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
echo ""
echo "=== Summary ==="
echo "Total PRs analyzed: $total"
if [[ "$total" -gt 0 ]]; then
  echo "Triggers unit tests: $count_unit ($(( count_unit * 100 / total ))%)"
  echo "  Hub-affected:  $count_hub_affected (hub's dependency closure touched, its tests always run)"
  echo "  Beneficiary:   $count_beneficiary (java change outside hub closure: a skip tool could help here)"
  echo "  CI-only:       $count_ci_only (workflow files only: most skip tools fall back to full build)"
  echo "No unit trigger:   $count_no_unit (UI, docs, etc.)"
  echo ""
  echo "Beneficiary share of total: $(( count_beneficiary * 100 / total ))% -- this is the ceiling for"
  echo "module-level test-skipping techniques on this sample. Compare against the technique's"
  echo "implementation/maintenance cost before adopting."
else
  echo "No PRs found in range."
fi
