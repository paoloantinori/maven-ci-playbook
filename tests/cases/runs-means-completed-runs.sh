#!/usr/bin/env bash
# TASK-5: --runs N was documented as "the N latest completed runs" but
# implemented as `gh run list --limit N` followed by a filter, so it was an upper
# bound on runs EXAMINED, not a sample size. A busy repo's most recent runs are
# mostly in progress or cancelled, so a request for 20 samples silently yielded
# 6, under a header that still said 20. Both tools close by telling the reader a
# delta only counts if it clears the stddev across a meaningful N, which is not a
# claim either tool could make while shrinking N without saying so.
#
# Two halves, and both are needed. The first is that N is reached when the
# history allows it, which requires the scan to widen its listing window. The
# second is that when the history cannot supply N, the shortfall is reported with
# a reason rather than passed off as the answer.
#
# Both tools are exercised against the same scenarios because they share
# tools/lib/gh-runs.sh; the point of the shared helper is that they cannot drift
# into reporting different N for the same window.

# shellcheck source=../lib/assert.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"

# shellcheck source=../lib/gh-stub.sh
. "$TESTS_DIR/lib/gh-stub.sh"

# --- 1. --runs 3 yields 3, by widening the listing window ----------------
# runs-widening's three most recent runs are all unusable, so a single
# `--limit 3` listing finds nothing completed at all.
gh_stub_activate runs-widening || exit 1
run "$TOOLS_DIR/assess-job-timings.sh" --repo owner/name --workflow verify.yaml --runs 3
calls="$(cat "$GH_STUB_LOG")"
gh_stub_deactivate

assert_status 0 "timings --runs 3 succeeds where the first window held nothing completed"
assert_contains "$RUN_OUT" "Runs sampled:   3      (--runs 3)" "3 completed runs are sampled, as asked"
assert_contains "$RUN_OUT" "Runs listed:    6" "the window it had to open to get them is reported"
assert_contains "$RUN_OUT" "Runs completed: 3" "and how many of those were completed"
assert_not_contains "$RUN_OUT" "asked for 3" "no shortfall note, because there was no shortfall"
assert_contains "$calls" "--limit 3 " "the scan starts at the requested limit"
assert_contains "$calls" "--limit 6 " "and doubles it when that window is not enough"
assert_eq 3 "$(grep -c 'gh run view' <<<"$calls")" "exactly the 3 sampled runs are fetched"
assert_contains "$RUN_OUT" "Build" "and the timing table is built from them"
assert_matches "$RUN_OUT" 'Build[[:space:]]+3[[:space:]]+6m00s[[:space:]]+5m00s[[:space:]]+7m00s[[:space:]]+0m49s' \
  "Build reports N=3 over 300s/360s/420s: mean 6m00s, stddev 0m49s"

# The sibling tool must reach the same sample from the same window.
gh_stub_activate runs-widening || exit 1
run "$TOOLS_DIR/assess-experiment-accuracy.sh" --repo owner/name --workflow verify.yaml \
  --control-pattern 'Unit Tests / ' --shadow-pattern 'Unit Tests \(Scalpel\) / ' --runs 3
gh_stub_deactivate

assert_status 0 "accuracy --runs 3 succeeds on the same scenario"
assert_contains "$RUN_OUT" "Runs sampled:   3      (--runs 3)" "and samples the same 3 completed runs"
assert_contains "$RUN_OUT" "Runs listed:    6" "reporting the same window"
assert_contains "$RUN_OUT" "Total pairs:          3" "with one control/shadow pair per sampled run"

# --- 2. when N cannot be reached, say so and say why ---------------------
# timings-basic holds 6 runs, only 3 of them completed, so --runs 6 cannot be
# satisfied however wide the window gets.
gh_stub_activate timings-basic || exit 1
run "$TOOLS_DIR/assess-job-timings.sh" --repo owner/name --workflow verify.yaml --runs 6
gh_stub_deactivate

assert_status 0 "a short history is not an error"
assert_contains "$RUN_OUT" "Runs listed:    6" "the listed count is reported"
assert_contains "$RUN_OUT" "Runs completed: 3" "separately from the completed count"
assert_contains "$RUN_OUT" "Runs sampled:   3      (asked for 6: the workflow has only 6 run(s) in this repo/branch, 3 of them completed)" \
  "and the sampled count carries the reason it fell short"
assert_not_contains "$RUN_OUT" "Runs scanned" "the old single ambiguous count is gone"

# --- 3. the sample is bounded by the branch, and still reported ----------
gh_stub_activate timings-basic || exit 1
run "$TOOLS_DIR/assess-job-timings.sh" --repo owner/name --workflow verify.yaml --runs 6 --branch main
gh_stub_deactivate

assert_status 0 "--branch main succeeds"
assert_contains "$RUN_OUT" "Runs listed:    1" "the branch-scoped window holds one run"
assert_contains "$RUN_OUT" "Runs sampled:   1      (asked for 6:" "and the shortfall is reported against the branch, not the repo"

# --- 4. --runs still refuses a value that is not a sample size -----------
run "$TOOLS_DIR/assess-job-timings.sh" --repo owner/name --workflow verify.yaml --runs abc
assert_status_nonzero "a non-numeric --runs exits non-zero"
assert_contains "$RUN_ERR" "--runs must be a positive integer" "and says why"
run "$TOOLS_DIR/assess-job-timings.sh" --repo owner/name --workflow verify.yaml --runs 0
assert_status_nonzero "--runs 0 exits non-zero"
run "$TOOLS_DIR/assess-experiment-accuracy.sh" --repo owner/name --workflow verify.yaml \
  --control-pattern 'a' --shadow-pattern 'b' --runs abc
assert_status_nonzero "the sibling tool validates --runs identically"
assert_contains "$RUN_ERR" "--runs must be a positive integer" "with the same message"
