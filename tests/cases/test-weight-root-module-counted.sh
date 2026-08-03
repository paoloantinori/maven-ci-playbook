#!/usr/bin/env bash
# TASK-2: the reactor root's own src/test files were counted in neither the rows
# nor the denominator, so every other module's SHARE was computed against a short
# total and the hub verdict could flip.
#
# Fixture root-hub is the shape the defect was filed against: root=5, app=3,
# lib=1, true total 9. Pre-fix the tool printed "Total test files (top-level
# modules only): 4", app at 75.0%, and flagged app as a hub. app's true share is
# 33.3%, below the default 40% threshold.
#
# Asserted on content, not just status: the pre-fix run also exits 0, which is
# exactly what made the defect expensive.

# shellcheck source=../lib/assert.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"

run "$TOOLS_DIR/assess-test-weight.sh" "$MAVEN_FIXTURES/root-hub"

assert_status 0 "root-hub exits 0"
assert_contains "$RUN_OUT" "Total test files: 9" "the total is the true reactor count, not the short one"
assert_matches "$RUN_OUT" '<root>[[:space:]]+5[[:space:]]+55\.6%' "the root module gets its own row at 55.6%"
assert_matches "$RUN_OUT" 'app[[:space:]]+3[[:space:]]+33\.3%' "app is 3/9 = 33.3%, not 3/4 = 75.0%"
assert_matches "$RUN_OUT" 'lib[[:space:]]+1[[:space:]]+11\.1%' "lib is 1/9 = 11.1%"
assert_contains "$RUN_OUT" "HUB: <root> holds 55.6%" "the hub verdict goes to the root module"
assert_not_contains "$RUN_OUT" "HUB: app" "app is NOT flagged as a hub at the default 40% threshold"
assert_not_contains "$RUN_OUT" "top-level modules only" "the short-total caption is gone"
