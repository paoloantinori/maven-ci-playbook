#!/usr/bin/env bash
# TASK-28 review finding: the classification loop reads each config pattern as
# `grep -qE ... && echo true || echo false`, and that idiom folds grep's exit 2
# (invalid regex) into "false", identically to a genuine non-match. One
# unbalanced parenthesis in a config file therefore sent EVERY PR to NO_UNIT and
# printed "Beneficiary share of classified: 0%" at exit 0, with nothing dropped,
# so not even the drop-rate warning fired.
#
# 0% is the disqualifying verdict in playbook/01-assess-first.md's decision
# table, which makes this the most expensive way this tool can be wrong: a typo
# in a config file could retire a technique.
#
# The scenario is otherwise healthy (one listed PR with a real java diff), so a
# pass here cannot come from there being nothing to classify.

# shellcheck source=../lib/assert.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"

# shellcheck source=../lib/gh-stub.sh
. "$TESTS_DIR/lib/gh-stub.sh"

gh_stub_activate pr-mix-bad-regex || exit 1
run "$TOOLS_DIR/assess-pr-mix.sh" --repo owner/name --config "$GH_STUB_DIR/pr-mix.conf" --since 2026-07-01
calls="$(cat "$GH_STUB_LOG")"
gh_stub_deactivate

assert_status 1 "an invalid regex in the config exits non-zero"
assert_empty "$RUN_OUT" "nothing is printed on stdout"
assert_contains "$RUN_ERR" "JAVA_PATTERNS is not a valid 'grep -E' pattern" "stderr names the offending key"
assert_contains "$RUN_ERR" "every PR would be" "and says what the consequence would have been"
assert_contains "$RUN_ERR" "JAVA_PATTERNS=app/(|core/|serdes/" "and quotes the pattern back"
assert_not_contains "$RUN_OUT" "NO_UNIT" "no PR is misclassified as untested"
assert_not_contains "$RUN_OUT" "Beneficiary share of classified: 0%" "and no 0% ceiling is published"

# Rejected before any API call: a config that cannot classify anything must not
# cost a hundred `gh pr diff` requests first.
assert_empty "$calls" "the run is rejected before gh is called at all"

# The control: the same tool, the same scenario shape, a valid config. Without
# this the case could be satisfied by a tool that rejects every config.
gh_stub_activate pr-mix-basic || exit 1
run "$TOOLS_DIR/assess-pr-mix.sh" --repo owner/name --config "$GH_STUB_DIR/pr-mix.conf" --since 2026-07-01
gh_stub_deactivate
assert_status 0 "a valid config is still accepted"
assert_contains "$RUN_OUT" "HUB_AFFECTED" "and still classifies PRs"
