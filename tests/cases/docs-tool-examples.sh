#!/usr/bin/env bash
# TASK-26: the example outputs under tools/examples/ are documentation that is
# also a test. Each was captured from a real invocation against a committed
# fixture, with the fixture's absolute path normalised to @FIXTURE@ so the file
# is diff-stable across checkouts. This case regenerates each output the same
# way and asserts it still matches the captured example. If a tool's behaviour
# drifts from what tools/README.md shows a reader, this fails, which is the same
# move tests/checks/check-shared-figures.sh makes for the prose numbers.

# shellcheck source=../lib/assert.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"

# shellcheck source=../lib/gh-stub.sh
. "$TESTS_DIR/lib/gh-stub.sh"

EXAMPLES="$REPO_ROOT/tools/examples"
FLAT="$MAVEN_FIXTURES/flat"
tmp=$(mktemp)
trap 'rm -f "$tmp"' EXIT

# Each example is regenerated from its fixture with the fixture path normalised
# to @FIXTURE@ (the same substitution that produced the captured file), then
# diffed against the committed example. normalize_fixture_path rewrites the
# fixture's absolute path in place.

regen_and_check() {
  local label="$1" example="$2"
  shift 2
  # "$@" is the command + args; its stdout+stderr go to $tmp, then normalised.
  "$@" >"$tmp" 2>&1
  normalize_fixture_path "$tmp" "$FLAT"
  assert_golden "$EXAMPLES/$example" "$tmp" "$label example output matches the captured file"
}

# --- assess-test-weight.sh: human table and --json, flat fixture ------------
regen_and_check "test-weight table" test-weight.flat.txt \
  "$TOOLS_DIR/assess-test-weight.sh" "$FLAT"
# The JSON example is pretty-printed (jq .), so regenerate the same way.
"$TOOLS_DIR/assess-test-weight.sh" "$FLAT" --json 2>&1 | jq . >"$tmp"
normalize_fixture_path "$tmp" "$FLAT"
assert_golden "$EXAMPLES/test-weight.flat.json" "$tmp" "test-weight --json example matches"

# --- assess-dependency-closure.sh: human report, flat fixture, hub=core -----
# Runs Maven against the fixture POMs (they build under mvn validate).
regen_and_check "dependency-closure report" dependency-closure.flat.txt \
  "$TOOLS_DIR/assess-dependency-closure.sh" "$FLAT" --hub core

# --- the three gh-backed tools, each under the scenario its golden used -----
gh_stub_activate pr-mix-basic || exit 1
regen_and_check "pr-mix" pr-mix.basic.txt \
  "$TOOLS_DIR/assess-pr-mix.sh" --repo owner/name --config "$GH_STUB_DIR/pr-mix.conf" --since 2026-07-01
gh_stub_deactivate

gh_stub_activate timings-basic || exit 1
regen_and_check "job-timings multi-run" job-timings.multi.txt \
  "$TOOLS_DIR/assess-job-timings.sh" --repo owner/name --workflow verify.yaml --runs 6
gh_stub_deactivate

gh_stub_activate accuracy-pairing || exit 1
regen_and_check "experiment-accuracy" experiment-accuracy.pairing.txt \
  "$TOOLS_DIR/assess-experiment-accuracy.sh" --repo owner/name --workflow verify.yaml \
  --control-pattern 'Unit Tests / ' --shadow-pattern 'Unit Tests (Scalpel) / ' --runs 5
gh_stub_deactivate

_assert_finish
