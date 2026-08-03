#!/usr/bin/env bash
# Every committed Maven fixture golden, byte for byte.
#
# This is the regression floor for assess-test-weight.sh. Three of the fixtures
# exist only to lock in behaviour that was already correct when they landed and
# would be easy to break in passing: target/ exclusion (target-noise), module and
# file names containing spaces (odd-names), and .kt counting alongside .java
# (kotlin). The rest carry defects that were found and fixed: root-hub and
# root-tests (TASK-2 and its src/ double-count regression) and nested-category
# (the depth-capped category glob and the find|grep -q pipefail false negative).
#
# The goldens hold stdout, except for `empty`, whose golden is the stderr line it
# must fail with.

# shellcheck source=../lib/assert.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"

for fixture in empty flat kotlin nested-category odd-names root-hub root-tests target-noise; do
  dir="$MAVEN_FIXTURES/$fixture"
  run "$TOOLS_DIR/assess-test-weight.sh" "$dir"

  if [[ "$fixture" == "empty" ]]; then
    assert_status 1 "$fixture: a reactor with no test files exits 1"
    assert_empty "$RUN_OUT" "$fixture: prints no table"
    normalize_fixture_path "$RUN_ERR_FILE" "$dir"
    assert_golden "$dir/expected.txt" "$RUN_ERR_FILE" "$fixture: stderr matches expected.txt"
    continue
  fi

  assert_status 0 "$fixture: exits 0"
  normalize_fixture_path "$RUN_OUT_FILE" "$dir"
  assert_golden "$dir/expected.txt" "$RUN_OUT_FILE" "$fixture: stdout matches expected.txt"
done
