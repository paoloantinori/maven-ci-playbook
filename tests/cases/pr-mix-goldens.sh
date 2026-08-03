#!/usr/bin/env bash
# The pr-mix-basic golden, byte for byte, plus the call log that goes with it.
#
# The call log is a golden in its own right because two of the tool's promises
# are invisible in its stdout: that a non-rate-limit error is NOT retried (PR
# 106, exactly one call), and that the retry backoff is 5s then 10s with no
# fourth sleep after the final attempt. The trailing sleep was real, and cost
# 30s per permanently failing PR (about 25 minutes across a 100-PR window)
# before the run gave up anyway.
#
# The sleeps are recorded by tests/stubs/sleep rather than served, so this case
# asserts a 20-second backoff schedule in about a tenth of a second.

# shellcheck source=../lib/assert.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"

# shellcheck source=../lib/gh-stub.sh
. "$TESTS_DIR/lib/gh-stub.sh"

gh_stub_activate pr-mix-basic || exit 1
run "$TOOLS_DIR/assess-pr-mix.sh" --repo owner/name --config "$GH_STUB_DIR/pr-mix.conf" --since 2026-07-01
cp "$GH_STUB_LOG" "$TEST_TMP/calls.txt"
gh_stub_deactivate

assert_status 0 "pr-mix-basic exits 0"
assert_golden "$GH_FIXTURES/pr-mix-basic/expected-pr-mix.txt" "$RUN_OUT_FILE" \
  "stdout matches expected-pr-mix.txt"
assert_golden "$GH_FIXTURES/pr-mix-basic/expected-calls.txt" "$TEST_TMP/calls.txt" \
  "the gh and sleep calls match expected-calls.txt"

calls="$(cat "$TEST_TMP/calls.txt")"
assert_eq 1 "$(grep -c 'gh pr diff 106 ' <<<"$calls")" "PR 106 (not a rate limit) is fetched exactly once, never retried"
assert_eq 3 "$(grep -c 'gh pr diff 107 ' <<<"$calls")" "PR 107 (rate limited every time) is attempted three times"
assert_eq 2 "$(grep -c 'sleep 5' <<<"$calls")" "two 5-second backoffs, one per first retry"
assert_eq 1 "$(grep -c 'sleep 10' <<<"$calls")" "one 10-second backoff, before the last attempt"
assert_eq 0 "$(grep -c 'sleep 15' <<<"$calls")" "no sleep after the final attempt, which would buy nothing"
