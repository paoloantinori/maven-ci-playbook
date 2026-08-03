#!/usr/bin/env bash
# tests/run-tests.sh -- run every case under tests/cases/.
#
#   ./tests/run-tests.sh                 run everything
#   ./tests/run-tests.sh test-weight     run the cases whose name contains that
#   ./tests/run-tests.sh --list          print the case names and exit
#
# Each case is a standalone bash script that sources tests/lib/assert.sh; this
# runner only executes them and reads their exit status: 0 passed, 77 skipped,
# anything else failed. Nothing is generated, nothing is installed, and the only
# requirements are the ones the tools already have (bash, jq, python3, and a gh
# that is never the real one: tests/stubs/gh stands in for it).
#
# TOOLS_DIR selects the implementation under test and defaults to ./tools. Point
# it at an older checkout to prove a case is load-bearing:
#
#   git archive 0c7231c^ tools | tar -x -C /tmp/prefix
#   TOOLS_DIR=/tmp/prefix/tools ./tests/run-tests.sh
#
# Exit status: 0 if every case passed or skipped, 1 otherwise.
set -uo pipefail

TESTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CASES_DIR="$TESTS_DIR/cases"

if [[ ! -d "$CASES_DIR" ]]; then
  printf 'run-tests: no cases directory at %s\n' "$CASES_DIR" >&2
  exit 1
fi

all_cases=()
for f in "$CASES_DIR"/*.sh; do
  [[ -f "$f" ]] || continue
  all_cases+=("$f")
done

if (( ${#all_cases[@]} == 0 )); then
  printf 'run-tests: no case files in %s\n' "$CASES_DIR" >&2
  exit 1
fi

if [[ "${1:-}" == "--list" ]]; then
  for f in "${all_cases[@]}"; do
    printf '%s\n' "$(basename "$f" .sh)"
  done
  exit 0
fi

selected=()
if (( $# > 0 )); then
  for pattern in "$@"; do
    matched=0
    for f in "${all_cases[@]}"; do
      if [[ "$(basename "$f" .sh)" == *"$pattern"* ]]; then
        selected+=("$f")
        matched=1
      fi
    done
    if (( matched == 0 )); then
      printf 'run-tests: no case matches "%s"\n' "$pattern" >&2
      exit 1
    fi
  done
else
  selected=("${all_cases[@]}")
fi

printf '# tools under test: %s\n' "${TOOLS_DIR:-$TESTS_DIR/../tools}"
printf '# cases: %d\n\n' "${#selected[@]}"

passed=0
failed=0
skipped=0
failed_names=()
skipped_names=()

for f in "${selected[@]}"; do
  name="$(basename "$f" .sh)"
  printf '# ==== %s\n' "$name"
  bash "$f"
  status=$?
  case "$status" in
    0)  passed=$((passed + 1));  printf 'PASS %s\n\n' "$name" ;;
    77) skipped=$((skipped + 1)); skipped_names+=("$name")
        printf 'SKIP %s\n\n' "$name" ;;
    *)  failed=$((failed + 1)); failed_names+=("$name")
        printf 'FAIL %s (exit %d)\n\n' "$name" "$status" ;;
  esac
done

printf '=== %d passed, %d failed, %d skipped\n' "$passed" "$failed" "$skipped"
# Named, not just counted. A skip is not a pass, and "14 passed, 1 skipped" in a
# log nobody scrolls through is how a case that has stopped running anywhere
# keeps looking like coverage. .github/workflows/ci.yml reads these SKIP lines
# back and puts them in the run summary for the same reason.
if (( skipped > 0 )); then
  printf 'skipped cases: %s\n' "${skipped_names[*]}"
fi
if (( failed > 0 )); then
  printf 'failed cases: %s\n' "${failed_names[*]}"
  exit 1
fi
exit 0
