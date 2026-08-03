#!/usr/bin/env bash
# TASK-28 review finding: TASK-4 counted the PRs that were dropped one at a time,
# but the whole listing could still fail silently. The loop consumed
# `done < <(gh pr list ...)`, a process substitution, whose exit status is
# invisible, so a repo typo, an expired token, a network failure or a search
# qualifier GitHub rejects all arrived at the summary as zero listed PRs and
# printed "No PRs found in range." at exit 0, byte-identical to the genuine
# empty-window answer.
#
# Exit status is asserted AND the output is, because the pre-fix behaviour is
# indistinguishable from pr-mix-empty by content alone.

# shellcheck source=../lib/assert.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"

# shellcheck source=../lib/gh-stub.sh
. "$TESTS_DIR/lib/gh-stub.sh"

gh_stub_activate pr-mix-list-failure || exit 1
run "$TOOLS_DIR/assess-pr-mix.sh" --repo owner/name --config "$GH_STUB_DIR/pr-mix.conf" --since 2026-07-01
gh_stub_deactivate

assert_status 1 "a failing gh pr list exits non-zero"
assert_contains "$RUN_ERR" "gh pr list failed, so no sample was collected" "stderr says the sample was never collected"
assert_contains "$RUN_ERR" "data-collection failure, not a finding about owner/name" "and that this is not a finding about the repo"
assert_contains "$RUN_ERR" "Could not resolve to a Repository" "and quotes what gh actually reported"
assert_not_contains "$RUN_OUT" "No PRs found in range" "it is NOT reported as an empty window"
assert_not_contains "$RUN_OUT" "=== Summary ===" "no summary is printed over a sample that does not exist"
assert_not_contains "$RUN_OUT" "Beneficiary share" "and no beneficiary figure"
