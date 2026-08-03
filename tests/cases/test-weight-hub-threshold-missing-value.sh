#!/usr/bin/env bash
# TASK-3, second half: `--hub-threshold` with no value read a bare "$2" under
# `set -u` and died with a raw shell diagnostic and no usage line:
#
#   ./tools/assess-test-weight.sh: line 57: $2: unbound variable
#
# That failure is at least loud, so the exit status is unchanged by the fix (1
# either way) and only the output distinguishes the two. This case therefore
# asserts on the message, and specifically on the ABSENCE of the shell trace: a
# tool that dies in its own argument parser tells the user nothing about which
# flag was wrong.

# shellcheck source=../lib/assert.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"

run "$TOOLS_DIR/assess-test-weight.sh" "$MAVEN_FIXTURES/flat" --hub-threshold

assert_status_nonzero "--hub-threshold with no value exits non-zero"
assert_empty "$RUN_OUT" "prints no table"
assert_contains "$RUN_ERR" "--hub-threshold requires a value" "names the flag that was wrong"
assert_contains "$RUN_ERR" "Usage:" "prints the usage line"
assert_not_contains "$RUN_ERR" "unbound variable" "is not a raw bash unbound-variable trace"
