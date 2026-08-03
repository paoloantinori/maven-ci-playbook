#!/usr/bin/env bash
# TASK-28 review finding: validating the threshold VALUE left the threshold FLAG
# NAME unguarded. `--hub-threshhold 90` (one typo) fell through the case
# statement's catch-all, became REPO_ROOT, the 90 was discarded as a surplus
# positional, and the tool printed a full hub verdict computed at the default 40
# threshold at exit 0. Same confident-wrong-answer failure as the unvalidated
# value, reached through the flag name instead.
#
# Argument order matters and is not incidental. Pre-fix the catch-all kept only
# the FIRST positional and discarded the rest, so it is the documented form
# (repo root first, typo'd flag after) that produced the confident wrong answer:
# the reactor was measured, the 90 was thrown away, and the verdict was computed
# at the default 40. With the flag first the pre-fix tool merely failed to find a
# pom.xml, which is loud but for the wrong reason.

# shellcheck source=../lib/assert.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"

run "$TOOLS_DIR/assess-test-weight.sh" "$MAVEN_FIXTURES/flat" --hub-threshhold 90
assert_status_nonzero "a mistyped flag name exits non-zero"
assert_empty "$RUN_OUT" "prints no table"
assert_contains "$RUN_ERR" "unknown option: --hub-threshhold" "names the unrecognised flag"
assert_not_contains "$RUN_OUT" "threshold: 40%" "no verdict is computed at the default threshold"
assert_not_contains "$RUN_OUT" "HUB: core" "and no hub is flagged at a threshold nobody asked for"

# The flag-first form of the same typo, which must be rejected for the same
# reason rather than becoming a repo path that happens not to exist.
run "$TOOLS_DIR/assess-test-weight.sh" --hub-threshhold 90 "$MAVEN_FIXTURES/flat"
assert_status_nonzero "the flag-first form also exits non-zero"
assert_contains "$RUN_ERR" "unknown option: --hub-threshhold" "and is rejected as a flag, not as a missing pom.xml"
assert_not_contains "$RUN_ERR" "pom.xml not found" "the diagnostic is about the flag, not about a path nobody typed"

# The same defect in its other form: the discarded 90 landed as a second
# positional. A tool that silently takes the first path and ignores the rest is
# one typo away from measuring the wrong repository.
run "$TOOLS_DIR/assess-test-weight.sh" "$MAVEN_FIXTURES/flat" "$MAVEN_FIXTURES/kotlin"
assert_status_nonzero "a second positional argument exits non-zero"
assert_empty "$RUN_OUT" "prints no table"
assert_contains "$RUN_ERR" "unexpected extra argument" "says which argument was surplus"

# The control: the correctly spelled flag is still accepted with the same value.
run "$TOOLS_DIR/assess-test-weight.sh" --hub-threshold 90 "$MAVEN_FIXTURES/flat"
assert_status 0 "the correctly spelled flag is accepted before the path"
assert_contains "$RUN_OUT" "=== Hub detection (threshold: 90%) ===" "and the value is used"
assert_not_contains "$RUN_OUT" "HUB:" "nothing in flat clears 90%"
