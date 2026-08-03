#!/usr/bin/env bash
# TASK-18: the same measured quantity is stated in several documents and they
# drift. case-studies/scalpel-affected-modules.md published `app`'s share of
# Apicurio Registry's test files as 49.4% while playbook/01-assess-first.md, the
# document it cited for that number, said 48.6%; the reactor total was 615 in
# one and 625 in the other. Corrected in b5fde86 (TASK-17), by hand, after a
# human noticed.
#
# tests/checks/check-shared-figures.sh reads shared-figures.conf and asserts
# that every document agrees with it. The load-bearing assertion here is the
# last one: run against the pre-correction case study, the check reports both
# stale figures by file, line and value. Everything before it covers the ways a
# phrase-matching check can go quietly wrong.
#
# The synthetic manifests below are deliberately tiny. The real one is exercised
# against the real documents by the last two blocks and by CI.

# shellcheck source=../lib/assert.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"

CHECK="$REPO_ROOT/tests/checks/check-shared-figures.sh"

TREE="$TEST_TMP/tree"
mkdir -p "$TREE/docs"

write_manifest() { cat >"$TREE/shared-figures.conf"; }

cat >"$TREE/docs/a.md" <<'EOF'
The hub holds 48.6% of test files, measured on a Monday. A second document
says the hub holds 48.6% of test files as well, and the phrase wraps across
a line break exactly like this one, holds 48.6% of
test files, because these documents are wrapped at 80 columns.
EOF

write_manifest <<'EOF'
[scan]
path = docs

[hub-share]
value    = 48.6
source   = a tool, in a test
measured = 2026-08-03
pattern  = holds {N}% of test files
EOF
run "$CHECK" "$TREE"
assert_status 0 "documents that agree with the manifest pass"
assert_contains "$RUN_OUT" "3 occurrence(s)" "including the occurrence split across a line break"

# The drift the check exists for.
printf 'The hub holds 49.4%% of test files, per the other document.\n' >"$TREE/docs/b.md"
run "$CHECK" "$TREE"
assert_status_nonzero "a document stating a different value fails"
assert_contains "$RUN_ERR" "docs/b.md:1" "the failure names the file and line"
assert_contains "$RUN_ERR" "is 48.6 (measured 2026-08-03) but this line states 49.4" "and both values, with the measurement date"
rm "$TREE/docs/b.md"

# A correction note that names the old value in some other phrasing is not a
# drift, and must not be reported as one. This is why patterns are phrases: this
# repository keeps its superseded figures on purpose.
cat >>"$TREE/docs/a.md" <<'EOF'

*Figures corrected.* An earlier version gave that share as 49.4%, which was
304/615 rather than 304/625.
EOF
run "$CHECK" "$TREE"
assert_status 0 "a superseded value inside a correction note is not a drift"

# When a correction note does restate the canonical phrase, exempt is the escape
# hatch, and it is per line rather than per file or per value.
cat >>"$TREE/docs/a.md" <<'EOF'

Before the fix this document said the hub holds 49.4% of test files. (stale)
EOF
run "$CHECK" "$TREE"
assert_status_nonzero "a correction note that does restate the phrase fails until it is exempted"
write_manifest <<'EOF'
[scan]
path = docs

[hub-share]
value    = 48.6
source   = a tool, in a test
measured = 2026-08-03
pattern  = holds {N}% of test files
exempt   = (stale)
EOF
run "$CHECK" "$TREE"
assert_status 0 "an exempt line is skipped"
assert_contains "$RUN_OUT" "3 occurrence(s)" "and the exempted occurrence is not counted as checked"

# An exemption that no longer exempts anything is an error: it would otherwise
# sit there pre-authorising a future wrong number on that line.
write_manifest <<'EOF'
[scan]
path = docs

[hub-share]
value    = 48.6
source   = a tool, in a test
measured = 2026-08-03
pattern  = holds {N}% of test files
exempt   = (stale)
exempt   = a phrase that appears nowhere
EOF
run "$CHECK" "$TREE"
assert_status_nonzero "an exempt that matches nothing fails"
assert_contains "$RUN_ERR" "exempts nothing" "and says so"

# The silent failure mode of any phrase-based check: the phrase stops appearing,
# the check compares nothing and passes on having done no work.
write_manifest <<'EOF'
[scan]
path = docs

[hub-share]
value    = 48.6
source   = a tool, in a test
measured = 2026-08-03
pattern  = accounts for {N}% of test files
EOF
run "$CHECK" "$TREE"
assert_status_nonzero "a pattern that matches nothing fails rather than passing vacuously"
assert_contains "$RUN_ERR" "matched no unexempted text" "and names the pattern to fix"

# The manifest is checked before the documents are.
write_manifest <<'EOF'
[scan]
path = docs

[hub-share]
value    = 48.6
source   = a tool, in a test
measured = August 2026
patern   = holds {N}% of test files
EOF
run "$CHECK" "$TREE"
assert_status_nonzero "a malformed manifest fails"
assert_contains "$RUN_ERR" "is not a YYYY-MM-DD date" "an undated figure is rejected"
assert_contains "$RUN_ERR" "unknown key 'patern'" "and a mistyped key is not silently ignored"
assert_contains "$RUN_ERR" "has no 'pattern'" "which leaves the figure with nothing to match"

write_manifest <<'EOF'
[scan]
path = docs
path = nowhere

[hub-share]
value    = 48.6
source   = a tool, in a test
measured = 2026-08-03
pattern  = holds {N}% of test files
EOF
run "$CHECK" "$TREE"
assert_status_nonzero "a scan path that does not exist fails"
assert_contains "$RUN_ERR" "does not exist" "rather than silently scanning fewer documents"

# The repository as it stands, which is what CI runs.
run "$CHECK" "$REPO_ROOT"
assert_status 0 "the repository's own documents agree with shared-figures.conf"
assert_matches "$RUN_OUT" "[0-9]+ figure\(s\), [0-9]+ occurrence\(s\)" "and the check reports what it compared"

# The proof. The pre-correction case study, checked against today's manifest,
# with every other document left as it is: both stale figures are reported.
if ! git -C "$REPO_ROOT" cat-file -e 'b5fde86^:case-studies/scalpel-affected-modules.md' 2>/dev/null; then
  skip_all "b5fde86 is not in this checkout, so the pre-correction case study cannot be reconstructed"
fi
HIST="$TEST_TMP/pre-correction"
mkdir -p "$HIST"
cp "$REPO_ROOT/shared-figures.conf" "$REPO_ROOT/README.md" "$HIST/"
cp -r "$REPO_ROOT/playbook" "$REPO_ROOT/case-studies" "$REPO_ROOT/skills" "$HIST/"
git -C "$REPO_ROOT" show 'b5fde86^:case-studies/scalpel-affected-modules.md' \
  >"$HIST/case-studies/scalpel-affected-modules.md"

run "$CHECK" "$HIST"
assert_status_nonzero "the pre-correction tree fails the check"
assert_contains "$RUN_ERR" "[test-weight-hub-share] is 48.6 (measured 2026-08-03) but this line states 49.4" \
  "the 49.4% drift is reported with both values"
assert_contains "$RUN_ERR" "[test-weight-reactor-files] is 625 (measured 2026-08-03) but this line states 615" \
  "and so is the 615 drift"
assert_contains "$RUN_ERR" "case-studies/scalpel-affected-modules.md" "in the document that carried them"
