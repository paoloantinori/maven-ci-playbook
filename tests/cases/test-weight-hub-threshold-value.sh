#!/usr/bin/env bash
# TASK-3: --hub-threshold was used unvalidated in an awk comparison,
# `pct+0 > threshold+0`. A non-numeric value coerces to 0 there, so EVERY module
# clears it and the tool printed a confident, fully formatted, entirely wrong
# structural verdict at exit 0:
#
#   === Hub detection (threshold: abc%) ===
#   HUB: core holds 50.0% of test files (> abc% threshold).
#   HUB: util holds 33.3% of test files (> abc% threshold).
#   HUB: api holds 16.7% of test files (> abc% threshold).
#
# The exit status alone proves nothing here: the pre-fix run exits 0 AND prints
# the table, so both halves are asserted.

# shellcheck source=../lib/assert.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"

FLAT="$MAVEN_FIXTURES/flat"

run "$TOOLS_DIR/assess-test-weight.sh" "$FLAT" --hub-threshold abc
assert_status_nonzero "a non-numeric --hub-threshold exits non-zero"
assert_empty "$RUN_OUT" "a non-numeric --hub-threshold prints no table on stdout"
assert_contains "$RUN_ERR" "--hub-threshold must be a number" "and says why on stderr"
assert_not_contains "$RUN_OUT$RUN_ERR" "HUB:" "no hub verdict is emitted for an unusable threshold"

# Out of range: 150 is numeric, so the regex check alone would let it through,
# and no module can ever exceed it. A threshold nothing can clear is a request
# nobody meant to make.
run "$TOOLS_DIR/assess-test-weight.sh" "$FLAT" --hub-threshold 150
assert_status_nonzero "an out-of-range --hub-threshold exits non-zero"
assert_empty "$RUN_OUT" "an out-of-range --hub-threshold prints no table"
assert_contains "$RUN_ERR" "between 0 and 100" "and says why"

# The control: valid thresholds still work, including a fractional one. Without
# this the case could be satisfied by a tool that rejects every threshold.
run "$TOOLS_DIR/assess-test-weight.sh" "$FLAT" --hub-threshold 33.2
assert_status 0 "a fractional threshold is accepted"
assert_contains "$RUN_OUT" "=== Hub detection (threshold: 33.2%) ===" "the threshold is echoed in the header"
assert_contains "$RUN_OUT" "HUB: core holds 50.0%" "core (50.0%) clears 33.2"
assert_contains "$RUN_OUT" "HUB: util holds 33.3%" "util (33.3%) clears 33.2"
assert_not_contains "$RUN_OUT" "HUB: api" "api (16.7%) does not"
