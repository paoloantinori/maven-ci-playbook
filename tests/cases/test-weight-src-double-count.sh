#!/usr/bin/env bash
# TASK-28 review finding: the fix for TASK-2 introduced a double count. A root
# that keeps fixture POMs under src/test/resources (the maven-plugin-testing-
# harness convention) makes bare src/ match the category-directory branch, so the
# root's own tests landed in BOTH the <root> row and a bogus "src" row.
#
# Fixture root-tests carries src/test/resources/fixture-project/pom.xml for
# exactly this. With the `src` skip removed the tool reported:
#
#   Total test files: 9
#   src        3    33.3%
#   <root>     3    33.3%
#   module-a   2    22.2%
#   module-b   1    11.1%
#
# and, because every share then sat below 40%, NO hub section at all. The
# inflated denominator is the defect; the missing hub verdict is what it costs.

# shellcheck source=../lib/assert.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"

run "$TOOLS_DIR/assess-test-weight.sh" "$MAVEN_FIXTURES/root-tests"

assert_status 0 "root-tests exits 0"
assert_contains "$RUN_OUT" "Total test files: 6" "the root's tests are counted once, not twice"
assert_not_contains "$RUN_OUT" $'\nsrc ' "no bogus 'src' row"
assert_matches "$RUN_OUT" '<root>[[:space:]]+3[[:space:]]+50\.0%' "the root row is 3 files at 50.0%"
assert_contains "$RUN_OUT" "HUB: <root> holds 50.0%" "the hub verdict survives the correct denominator"
