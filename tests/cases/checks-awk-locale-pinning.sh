#!/usr/bin/env bash
# TASK-36: tests/cases/test-weight-numeric-locale.sh guards a real defect (a
# comma-decimal locale silently flipping the hub verdict) but it can only run
# where a comma-decimal locale and an awk that honours it are both present. A
# stock GitHub runner ships mawk, which ignores LC_NUMERIC, so on CI that case
# skipped and the fix it protects was unguarded: an edit dropping an LC_ALL=C
# would have gone green.
#
# tests/checks/check-awk-locale-pinning.sh is the guard that runs everywhere. It
# checks the shape of the fix rather than its effect, which is weaker, and it is
# the half that catches the realistic regression: someone adding a new awk call
# without the prefix.
#
# This case is the proof that the guard is load-bearing. It copies tools/, drops
# the LC_ALL=C from one awk invocation, and requires the checker to fail on that
# tree and to name the file and the line.

# shellcheck source=../lib/assert.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"

CHECK="$REPO_ROOT/tests/checks/check-awk-locale-pinning.sh"

# The control. Without it the case would be satisfied by a checker that fails on
# everything, which proves nothing about the pin.
run "$CHECK" "$REPO_ROOT"
assert_status 0 "the repository as it stands has no unpinned awk"
assert_contains "$RUN_OUT" "0 unpinned" "and the checker says so rather than saying nothing"
assert_matches "$RUN_OUT" "[1-9][0-9]* pinned awk invocation" "it found awk invocations to check, so it is not passing vacuously"

# The defect tree: one pinned invocation, unpinned. Nothing else is touched.
UNPINNED="$TEST_TMP/unpinned"
mkdir -p "$UNPINNED"
cp -r "$REPO_ROOT/tools" "$UNPINNED/tools"
# 0,/re/ bounds the substitution to the first match; s//awk/ reuses that regex.
sed -i '0,/LC_ALL=C awk/s//awk/' "$UNPINNED/tools/assess-test-weight.sh"

run "$CHECK" "$UNPINNED"
assert_status_nonzero "an unpinned awk fails the check"
assert_contains "$RUN_ERR" "tools/assess-test-weight.sh" "the failure names the file"
assert_contains "$RUN_ERR" "unpinned awk invocation" "and what is wrong with it"
assert_contains "$RUN_ERR" "1 unpinned awk invocation(s)" "and counts exactly the one that was broken"

# A prose mention of awk in a comment is not an invocation. tools/ explains in
# comments why the pin is there, and that explanation names awk repeatedly; a
# checker that flagged those would be unusable and would be silenced rather than
# fixed.
COMMENTS="$TEST_TMP/comments"
mkdir -p "$COMMENTS/tools"
cat >"$COMMENTS/tools/only-comments.sh" <<'EOF'
#!/usr/bin/env bash
# This script explains that awk is used elsewhere, and that gawk under
# POSIXLY_CORRECT honours LC_NUMERIC where mawk does not.
#   pct=$(awk -v c="$1" 'BEGIN { print c }')
echo unaffected
EOF
run "$CHECK" "$COMMENTS"
assert_status 0 "awk named in comments, including an indented example, is not an invocation"

# The scan must not silently find nothing to check.
EMPTY="$TEST_TMP/empty"
mkdir -p "$EMPTY/tools"
run "$CHECK" "$EMPTY"
assert_status_nonzero "a tools directory with no scripts fails rather than passing empty-handed"
assert_contains "$RUN_ERR" "no shell scripts" "and says that is why"
