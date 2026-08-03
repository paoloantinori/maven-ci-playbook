#!/usr/bin/env bash
# The remaining committed goldens for the three gh-driven tools, byte for byte,
# plus the two empty-result scenarios whose whole value is that they must not
# render as zeroes.
#
# assess-job-timings.sh, both modes, and assess-experiment-accuracy.sh with the
# pairing scenario that covers every pairing outcome the tool can produce
# (match, false negative, noise, unpaired, key collision, unreadable run).

# shellcheck source=../lib/assert.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"

# shellcheck source=../lib/gh-stub.sh
. "$TESTS_DIR/lib/gh-stub.sh"

# --- timings, single run -------------------------------------------------
gh_stub_activate timings-basic || exit 1
run "$TOOLS_DIR/assess-job-timings.sh" --repo owner/name --workflow verify.yaml --run 5001
gh_stub_deactivate
assert_status 0 "timings --run 5001 exits 0"
assert_golden "$GH_FIXTURES/timings-basic/expected-single-run.txt" "$RUN_OUT_FILE" \
  "single-run stdout matches expected-single-run.txt"

# --- timings, multi run --------------------------------------------------
gh_stub_activate timings-basic || exit 1
run "$TOOLS_DIR/assess-job-timings.sh" --repo owner/name --workflow verify.yaml --runs 6
gh_stub_deactivate
assert_status 0 "timings --runs 6 exits 0"
assert_golden "$GH_FIXTURES/timings-basic/expected-multi-run.txt" "$RUN_OUT_FILE" \
  "multi-run stdout matches expected-multi-run.txt"

# --- accuracy, the pairing scenario --------------------------------------
gh_stub_activate accuracy-pairing || exit 1
run "$TOOLS_DIR/assess-experiment-accuracy.sh" --repo owner/name --workflow verify.yaml \
  --control-pattern 'Unit Tests / ' --shadow-pattern 'Unit Tests \(Scalpel\) / ' --runs 5
gh_stub_deactivate
assert_status 0 "accuracy on accuracy-pairing exits 0"
assert_golden "$GH_FIXTURES/accuracy-pairing/expected-accuracy.txt" "$RUN_OUT_FILE" \
  "accuracy stdout matches expected-accuracy.txt"

# --- an empty run list is a failure, not a zero --------------------------
gh_stub_activate runs-empty || exit 1
run "$TOOLS_DIR/assess-job-timings.sh" --repo owner/name --workflow verify.yaml --runs 5
gh_stub_deactivate
assert_status 1 "timings exits 1 when no run completed"
assert_contains "$RUN_ERR" "No completed runs found for workflow 'verify.yaml'" "and says so on stderr"
assert_not_contains "$RUN_OUT" "MEAN" "printing no table rather than a table of zeroes"

# --- a real run with no usable timestamps is not a fast run --------------
gh_stub_activate runs-no-timestamps || exit 1
run "$TOOLS_DIR/assess-job-timings.sh" --repo owner/name --workflow verify.yaml --runs 5
gh_stub_deactivate
assert_status 1 "multi-run exits 1 when every job lacks usable timestamps"
assert_contains "$RUN_ERR" "No jobs with valid timestamps found across 1 runs" "naming how many runs were scanned"

# The single-run path answers the same condition with exit 0 and a sentence.
# Recorded here as observed behaviour, not endorsed: the asymmetry is filed as
# TASK-29, and pinning it means changing it has to be a deliberate act.
gh_stub_activate runs-no-timestamps || exit 1
run "$TOOLS_DIR/assess-job-timings.sh" --repo owner/name --workflow verify.yaml --run 5101
gh_stub_deactivate
assert_status 0 "single-run mode treats the same condition as a normal empty result (TASK-29)"
assert_contains "$RUN_OUT" "No jobs with valid start/complete timestamps found" "printing the explanation on stdout"
