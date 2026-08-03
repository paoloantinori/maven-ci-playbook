#!/usr/bin/env bash
# TASK-28 review finding, in both of its forms. A directory the caller cannot
# read is the common consequence of a container-run `mvn` leaving root-owned
# output in a checkout, and it used to be handled two different wrong ways:
#
#   1. An unreadable TOP-LEVEL module classified as "not a module": the -f test
#      on its pom.xml is false because the stat cannot be done, and the category
#      probe's find is silenced by 2>/dev/null. The module vanished from the
#      table and from the denominator at exit 0, which inflates every other
#      module's share and can flip the hub verdict.
#   2. An unreadable SUBDIRECTORY inside a module: find exits non-zero, its
#      message was swallowed by 2>/dev/null, pipefail turned it into the
#      pipeline's status and set -e killed the run, so the tool exited 1 having
#      printed nothing at all and with no clue why.
#
# Case 2 exits 1 before and after the fix, so the status proves nothing and only
# the message distinguishes them.

# shellcheck source=../lib/assert.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"

if [[ "$(id -u)" == "0" ]]; then
  skip_all "running as root, which ignores directory permissions, so nothing here would be unreadable"
fi

# --- 1. unreadable top-level module directory ----------------------------
reactor="$TEST_TMP/top-level"
cp -R "$MAVEN_FIXTURES/flat" "$reactor"
chmod 000 "$reactor/core"

run "$TOOLS_DIR/assess-test-weight.sh" "$reactor"
assert_status_nonzero "an unreadable top-level module fails the run"
assert_empty "$RUN_OUT" "no table is printed"
assert_contains "$RUN_ERR" "cannot read" "stderr names the unreadable directory"
assert_contains "$RUN_ERR" "$reactor/core" "and says which one it was"
assert_not_contains "$RUN_OUT" "Total test files: 3" "the short total is never published"
assert_not_contains "$RUN_OUT" "HUB: util" "and no hub verdict is derived from it"
chmod 755 "$reactor/core"

# --- 2. unreadable subdirectory inside a readable module -----------------
reactor2="$TEST_TMP/subdir"
cp -R "$MAVEN_FIXTURES/flat" "$reactor2"
chmod 000 "$reactor2/core/src/test/java"

run "$TOOLS_DIR/assess-test-weight.sh" "$reactor2"
assert_status_nonzero "an unreadable subdirectory inside a module fails the run"
assert_contains "$RUN_ERR" "cannot fully read" "stderr explains that the walk was incomplete"
assert_contains "$RUN_ERR" "Refusing to report a short count" "and why a partial count is not published"
chmod 755 "$reactor2/core/src/test/java"
