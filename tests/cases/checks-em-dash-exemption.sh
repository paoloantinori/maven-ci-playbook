#!/usr/bin/env bash
# TASK-30: the no-em-dash step in .github/workflows/ci.yml used to be a bare
# grep over every Markdown file, with no exemption. The rule is wanted and has
# not changed. What it could not do was let a document quote the character it
# bans, so CONTRIBUTING.md had to name U+2014 by code point and explain the
# workaround, and any before-and-after style example would have failed the build.
#
# tests/checks/check-em-dash.sh adds one escape hatch: a line carrying the
# literal marker is exempt. This case is the proof that the escape hatch did not
# cost the check its teeth. The load-bearing assertion is the first one: a stray
# em-dash in ordinary prose, which is the case the check exists for, still fails.
#
# The character is assembled from its UTF-8 bytes below rather than written out,
# so that this file does not itself need an exemption in order to describe the
# rule it is testing.

# shellcheck source=../lib/assert.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"

CHECK="$REPO_ROOT/tests/checks/check-em-dash.sh"
EM="$(printf '\xe2\x80\x94')"   # U+2014
MARKER='<!-- allow-em-dash -->'

TREE="$TEST_TMP/docs"
mkdir -p "$TREE"

# 1. The case the check exists for.
printf 'A sentence broken %s then explained.\n' "$EM" >"$TREE/stray.md"
run "$CHECK" "$TREE"
assert_status_nonzero "a stray em-dash in ordinary prose fails"
assert_contains "$RUN_ERR" "stray.md:1" "the failure names the file and line"
assert_contains "$RUN_ERR" "em-dash (U+2014) in prose" "and says what is wrong"

# 2. The exemption, on the line that uses it.
printf 'The banned character is %s, and this line quotes it. %s\n' "$EM" "$MARKER" >"$TREE/stray.md"
run "$CHECK" "$TREE"
assert_status 0 "a marked line may quote the character"
assert_contains "$RUN_OUT" "1 marked exemption" "and the exemption is counted, not hidden"

# 3. The exemption is per line, not per file. A file that legitimately quotes
# the character on one line must still be checked everywhere else, which is the
# property a per-file allowlist would have given away.
{
  printf 'The banned character is %s, quoted deliberately. %s\n' "$EM" "$MARKER"
  printf 'And here it slipped into prose %s like this.\n' "$EM"
} >"$TREE/stray.md"
run "$CHECK" "$TREE"
assert_status_nonzero "an unmarked line in a file that has a marked one still fails"
assert_contains "$RUN_ERR" "stray.md:2" "and it is the second line that is named"
assert_not_contains "$RUN_ERR" "stray.md:1" "while the marked line is not"

# 4. A marker that exempts nothing is an error. Otherwise exemptions accumulate
# on lines that no longer need them and pre-authorise a future em-dash there.
printf 'Nothing to exempt on this line. %s\n' "$MARKER" >"$TREE/stray.md"
run "$CHECK" "$TREE"
assert_status_nonzero "a marker on a line with no em-dash fails"
assert_contains "$RUN_ERR" "stale" "and is reported as stale rather than as an em-dash"

# 5. The control: clean prose passes, and the checker says how much it read.
printf 'Ordinary prose, no dashes of any kind.\n' >"$TREE/stray.md"
run "$CHECK" "$TREE"
assert_status 0 "clean prose passes"
assert_contains "$RUN_OUT" "0 em-dashes in prose across 1 file(s)" "and the count of files read is printed"

# 6. Nothing to scan is not a pass.
EMPTY="$TEST_TMP/empty"
mkdir -p "$EMPTY"
run "$CHECK" "$EMPTY"
assert_status_nonzero "a tree with no Markdown files fails rather than passing empty-handed"
assert_contains "$RUN_ERR" "no Markdown files" "and says that is why"

# 7. The repository itself, which is what CI runs.
run "$CHECK" "$REPO_ROOT"
assert_status 0 "the repository as it stands has no unmarked em-dash"
