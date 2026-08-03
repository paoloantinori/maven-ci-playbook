#!/usr/bin/env bash
# TASK-28 review finding: the hub percentage is formatted by one awk as a string
# and re-parsed by another awk for the comparison, so the two ends have to agree
# on the decimal separator. Under a comma-decimal locale a POSIX-mode awk formats
# 33.3 as "33,3", which the comparison coerces to 33. A module at 33.3% against a
# 33.2 threshold was flagged normally and silently NOT flagged in that
# environment, at exit 0, with the module's own row still reading "33,3%".
#
# The fix pins LC_ALL=C on every awk invocation, so the tool's arithmetic no
# longer depends on the environment it is run in.
#
# Driven with LC_ALL plus POSIXLY_CORRECT because gawk only honours LC_NUMERIC
# for output formatting in POSIX mode. Both are required; neither alone
# reproduces it. Where the locale or the awk cannot produce a comma decimal at
# all this case cannot test anything, so it skips with the reason stated rather
# than passing on a probe that never fired.
#
# The environment is handed to the tool through `env` rather than exported here:
# setting POSIXLY_CORRECT in a running bash also switches THIS shell into posix
# mode, which would change the framework's own behaviour underneath the test.

# shellcheck source=../lib/assert.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"

LOCALE=""
for candidate in de_DE.utf8 de_DE.UTF-8 fr_FR.utf8 fr_FR.UTF-8; do
  if LC_ALL="$candidate" locale >/dev/null 2>&1; then
    LOCALE="$candidate"
    break
  fi
done
[[ -n "$LOCALE" ]] || skip_all "no comma-decimal locale installed (looked for de_DE and fr_FR); this runner cannot reproduce the defect"

# The precondition, checked rather than assumed: an awk that ignores LC_NUMERIC
# (mawk, and gawk outside POSIX mode) prints 33.3 whatever the locale, and this
# case would then pass against the pre-fix tool as well, which makes it evidence
# of nothing.
probe="$(LC_ALL="$LOCALE" POSIXLY_CORRECT=1 awk 'BEGIN { printf "%.1f", 33.3 }')"
[[ "$probe" == *","* ]] || skip_all "awk prints '$probe' under LC_ALL=$LOCALE POSIXLY_CORRECT=1, so this awk does not honour the locale's decimal separator"

# flat is core 50.0%, util 33.3%, api 16.7%. 33.2 is the threshold that sits
# between util's true share and the 33 it degrades to.
run env LC_ALL=C POSIXLY_CORRECT=0 \
  "$TOOLS_DIR/assess-test-weight.sh" "$MAVEN_FIXTURES/flat" --hub-threshold 33.2
assert_status 0 "the control run in the C locale exits 0"
assert_contains "$RUN_OUT" "HUB: util holds 33.3%" "control: util at 33.3% clears the 33.2 threshold"
c_locale_out="$RUN_OUT"

run env LC_ALL="$LOCALE" POSIXLY_CORRECT=1 \
  "$TOOLS_DIR/assess-test-weight.sh" "$MAVEN_FIXTURES/flat" --hub-threshold 33.2
assert_status 0 "the run under LC_ALL=$LOCALE exits 0"
assert_contains "$RUN_OUT" "33.3%" "the percentage is formatted with a dot, not the locale's comma"
assert_not_contains "$RUN_OUT" "33,3" "no comma decimal reaches the output"
assert_contains "$RUN_OUT" "HUB: util holds 33.3%" "util at 33.3% still clears the 33.2 threshold"
assert_contains "$RUN_OUT" "HUB: core holds 50.0%" "and core is unaffected"
assert_eq "$c_locale_out" "$RUN_OUT" "the output is byte-identical in the C locale and in $LOCALE"
