#!/usr/bin/env bash
# @help
# assess-all.sh -- Run all four measurements and emit the assessment report skeleton.
#
# The ci-assessment skill (skills/ci-assessment/SKILL.md) defines a six-step
# pipeline and a strict report contract, but the only way to execute it was
# inside an AI coding agent. This driver runs the four measurements in
# dependency order, threads each one's output into the next, and emits the
# skill's Step 6 report skeleton with the MEASURED sections filled in and the
# VERDICT sections left empty for a human or an agent to complete.
#
# It does NOT invent verdicts. The skill's value is its confidence scoring and
# its refusal to let an unsupported claim into the recommendations table; a
# non-agent driver cannot reproduce that and does not pretend to. The
# recommendations table is emitted empty, with a pointer to the skill.
#
# It degrades honestly. If gh is unauthenticated, the reactor does not build,
# or the repo is single-module, the report names which measurements could not
# be taken and why, rather than looking complete.
#
# Usage:
#   ./assess-all.sh <repo-root> --repo OWNER/NAME --workflow NAME
#                   [--since YYYY-MM-DD] [--runs N] [--hub-threshold PCT]
#
# <repo-root>     path to the Maven reactor root (for Measurements 1 and 2)
# --repo          OWNER/NAME, for Measurements 3 and 4 (gh)
# --workflow      the CI workflow name, for Measurement 4
# --since         date for the PR-mix sample (Measurement 3), default 2 weeks back
# --runs          completed runs to sample for timing (Measurement 4), default 15
# --hub-threshold forwarded to assess-test-weight.sh (default 40)
# --java-patterns grep -E regex of paths that trigger unit tests, copied from the
#                  target repo's real paths-filter block. Fills the placeholder
#                  the closure tool leaves in the generated pr-mix config, so
#                  Measurement 3 can run. Without it, M3 is reported as not taken.
# --ci-patterns   grep -E regex of CI/workflow-only paths, from the same filter.
#
# Requires: the same as the five tools together (bash, jq, python3, gh, mvn).
# @end
set -euo pipefail

TOOLS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

REPO_ROOT=""
GH_REPO=""
WORKFLOW=""
SINCE=""
RUNS=15
HUB_THRESHOLD=40
JAVA_PATTERNS=""
CI_PATTERNS=""
USAGE="Usage: $0 <repo-root> --repo OWNER/NAME --workflow NAME [--since DATE] [--runs N] [--hub-threshold PCT] [--java-patterns REGEX] [--ci-patterns REGEX]"

require_value() {
  if [[ -z "${2:-}" ]]; then
    echo "Error: $1 requires a value." >&2
    echo "$USAGE" >&2
    exit 1
  fi
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --repo) require_value "$@"; GH_REPO="$2"; shift 2 ;;
    --workflow) require_value "$@"; WORKFLOW="$2"; shift 2 ;;
    --since) require_value "$@"; SINCE="$2"; shift 2 ;;
    --runs) require_value "$@"; RUNS="$2"; shift 2 ;;
    --hub-threshold) require_value "$@"; HUB_THRESHOLD="$2"; shift 2 ;;
    --java-patterns) require_value "$@"; JAVA_PATTERNS="$2"; shift 2 ;;
    --ci-patterns) require_value "$@"; CI_PATTERNS="$2"; shift 2 ;;
    -h|--help)
      sed -n '/^# @help$/,/^# @end$/{/^# @/d;s/^# \?//;p}' "$0"
      exit 0
      ;;
    -*)
      echo "Error: unknown option: $1" >&2
      echo "$USAGE" >&2
      exit 1
      ;;
    *)
      if [[ -n "$REPO_ROOT" ]]; then
        echo "Error: unexpected extra argument: $1" >&2
        echo "$USAGE" >&2
        exit 1
      fi
      REPO_ROOT="$1"
      shift
      ;;
  esac
done

if [[ -z "$REPO_ROOT" ]]; then
  echo "$USAGE" >&2
  exit 1
fi

if [[ ! -f "$REPO_ROOT/pom.xml" ]]; then
  echo "Error: $REPO_ROOT/pom.xml not found. Point this at a Maven reactor root." >&2
  exit 1
fi

if [[ -z "$GH_REPO" || -z "$WORKFLOW" ]]; then
  echo "Error: --repo and --workflow are required (Measurements 3 and 4 read GitHub)." >&2
  echo "$USAGE" >&2
  exit 1
fi

# --since defaults to two weeks back. Computed from date(1), not hardcoded, so a
# rerun months later does not sample a stale window. Format YYYY-MM-DD.
if [[ -z "$SINCE" ]]; then
  SINCE="$(date -u -d '14 days ago' +%Y-%m-%d 2>/dev/null || date -u -v-14d +%Y-%m-%d 2>/dev/null || true)"
  if [[ -z "$SINCE" ]]; then
    echo "Error: could not compute a default --since (GNU or BSD date needed). Pass --since explicitly." >&2
    exit 1
  fi
fi

# Scratch directory for intermediate config (the closure tool emits the pr-mix
# config). Removed on exit so a rerun is clean.
ALL_TMP="$(mktemp -d)"
trap 'rm -rf "$ALL_TMP"' EXIT
PMIX_CONF="$ALL_TMP/pr-mix.conf"

# Each measurement is captured as its tool's --json output (when the tool offers
# it) so the report carries the structured numbers, not a re-parse of a table.
# A measurement that fails is recorded as a reason string, not silently dropped,
# so the report names what it could not take and why (AC #4).
m1_json=""
m1_err=""
m2_json=""
m2_err=""
m3_json=""
m3_err=""
m4_json=""
m4_err=""

# --- Measurement 1: test-weight and hub detection --------------------------
if ! m1_json="$("$TOOLS_DIR/assess-test-weight.sh" "$REPO_ROOT" --hub-threshold "$HUB_THRESHOLD" --json 2>"$ALL_TMP/m1.err")"; then
  m1_err="$(<"$ALL_TMP/m1.err")"
  m1_json=""
fi

# The hub feeds Measurement 2. Extract it from M1's JSON if M1 succeeded and
# flagged one; otherwise M2 cannot run and is reported as blocked on M1.
HUB=""
if [[ -n "$m1_json" ]]; then
  HUB="$(printf '%s' "$m1_json" | jq -r '.hubs[0].name // empty')"
fi

# --- Measurement 2: dependency closure shape -------------------------------
# Runs Maven against the checkout. --emit-config threads the closure into M3,
# removing the hand-transcription that has caused config errors.
if [[ -n "$HUB" ]]; then
  if ! m2_json="$("$TOOLS_DIR/assess-dependency-closure.sh" "$REPO_ROOT" --hub "$HUB" --json --emit-config "$PMIX_CONF" 2>"$ALL_TMP/m2.err")"; then
    m2_err="$(<"$ALL_TMP/m2.err")"
    m2_json=""
  fi
else
  m2_err="Measurement 2 was not taken: Measurement 1 flagged no hub, so there is no closure to walk."
fi

# --- Measurement 3: PR mix -------------------------------------------------
# Needs the config M2 emitted. If M2 did not emit one (no hub, or reactor did
# not build), M3 is reported as blocked rather than run against an empty config.
# The generated config carries HUB_CLOSURE_PATTERNS (derived from the graph) but
# leaves JAVA_PATTERNS and CI_PATTERNS as placeholders, because those come from
# the repo's real CI path filters, which the dependency graph cannot know. If the
# caller supplied --java-patterns and --ci-patterns, fill them in here; otherwise
# pr-mix will refuse the placeholder config, and that refusal is recorded as the
# reason M3 was not taken (honest degradation, not an invented measurement).
if [[ -f "$PMIX_CONF" ]]; then
  if [[ -n "$JAVA_PATTERNS" && -n "$CI_PATTERNS" ]]; then
    # Replace the two placeholder lines. They are single KEY='value' lines the
    # closure tool wrote. Rewritten in bash (not sed) because the pattern value
    # can contain any regex metacharacter including / and |, which collide with
    # every common sed delimiter; a line-rewrite avoids the delimiter problem
    # entirely.
    rewritten=()
    while IFS= read -r line; do
      case "$line" in
        'JAVA_PATTERNS='*) rewritten+=("JAVA_PATTERNS='$JAVA_PATTERNS'") ;;
        'CI_PATTERNS='*) rewritten+=("CI_PATTERNS='$CI_PATTERNS'") ;;
        *) rewritten+=("$line") ;;
      esac
    done < "$PMIX_CONF"
    printf '%s\n' "${rewritten[@]}" > "$PMIX_CONF"
  fi
  if ! m3_json="$("$TOOLS_DIR/assess-pr-mix.sh" --repo "$GH_REPO" --config "$PMIX_CONF" --since "$SINCE" --json 2>"$ALL_TMP/m3.err")"; then
    m3_err="$(<"$ALL_TMP/m3.err")"
    m3_json=""
  fi
else
  m3_err="Measurement 3 was not taken: no pr-mix config was produced (Measurement 2 did not complete)."
fi

# --- Measurement 4: job timing variance ------------------------------------
if ! m4_json="$("$TOOLS_DIR/assess-job-timings.sh" --repo "$GH_REPO" --workflow "$WORKFLOW" --runs "$RUNS" --json 2>"$ALL_TMP/m4.err")"; then
  m4_err="$(<"$ALL_TMP/m4.err")"
  m4_json=""
fi

# --- Emit the Step 6 report skeleton ---------------------------------------
# The measured sections quote the JSON the tools produced (a reader or agent can
# pipe them through jq). The verdict/recommendations sections are EMPTY: this
# driver does not score confidence and does not recommend. A pointer to the
# skill stands in for those, exactly as the task contract requires (AC #3).
section() {
  # Print a measurement's JSON block if it succeeded, or its reason if not.
  local label="$1" json="$2" err="$3"
  echo "### $label"
  if [[ -n "$json" ]]; then
    printf '%s\n' "$json" | jq .
  else
    echo "**Not measured.** ${err:-(no reason recorded)}"
    echo
  fi
  echo
}

echo "# CI assessment report (auto-generated skeleton)"
echo
echo "Target reactor: \`$REPO_ROOT\`"
echo "GitHub repo: \`$GH_REPO\`, workflow: \`$WORKFLOW\`"
echo "PR-mix window: since $SINCE. Timing sample: $RUNS completed runs."
echo
echo "This report was generated by \`tools/assess-all.sh\`. It contains the four"
echo "measurements with no verdicts attached. The verdicts, confidence scores and"
echo "the recommendations table are deliberately left empty: filling them requires"
echo "the judgement in \`skills/ci-assessment/SKILL.md\`, which a non-agent driver"
echo "cannot reproduce. Run the skill against this report to complete it."
echo
echo "## Four Measurements"
echo
section "1. Test-weight distribution" "$m1_json" "$m1_err"
section "2. Dependency closure shape" "$m2_json" "$m2_err"
section "3. PR mix" "$m3_json" "$m3_err"
section "4. Job timing variance" "$m4_json" "$m4_err"
echo "## Verdicts and recommendations"
echo
echo "(empty) -- complete via \`skills/ci-assessment/SKILL.md\`."
echo
