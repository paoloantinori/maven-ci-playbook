#!/usr/bin/env bash
# TASK-4: a PR whose `gh pr diff` failed, and a PR whose diff was empty, both ran
# `continue` without incrementing any counter and without a warning. They
# vanished from the sample and from the headline. The tool then printed
# "Beneficiary share of total" with full confidence over whatever was left.
#
# BENEFICIARY% is the number playbook/01-assess-first.md calls the empirical
# ceiling for module-level test skipping, so a silently shrunk sample here is the
# exact failure this repository exists to prevent.
#
# Three scenarios, because the three outcomes must stay distinguishable:
#   pr-mix-basic       some dropped, some classified, warning fires
#   pr-mix-all-dropped everything dropped: not a 0% finding
#   pr-mix-empty       nothing listed: a real empty window
# shellcheck source=../lib/assert.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"

# shellcheck source=../lib/gh-stub.sh
. "$TESTS_DIR/lib/gh-stub.sh"

# --- 1. mixed: 8 listed, 5 classified, 3 dropped -------------------------
gh_stub_activate pr-mix-basic || exit 1
run "$TOOLS_DIR/assess-pr-mix.sh" --repo owner/name --config "$GH_STUB_DIR/pr-mix.conf" --since 2026-07-01
gh_stub_deactivate

assert_status 0 "pr-mix-basic exits 0"
assert_contains "$RUN_OUT" "#106    DROPPED(api)" "an API failure is printed as a dropped PR, not omitted"
assert_contains "$RUN_OUT" "#107    DROPPED(api)" "a PR rate-limited on every attempt is dropped, not empty"
assert_contains "$RUN_OUT" "#105    EMPTY_DIFF" "an empty diff gets its own class"
assert_contains "$RUN_OUT" "#108    HUB_AFFECTED" "a PR rate-limited once and then served is classified normally"
assert_contains "$RUN_OUT" "PRs listed:         8" "the summary reports how many PRs were listed"
assert_contains "$RUN_OUT" "PRs classified:     5" "and how many were actually classified"
assert_contains "$RUN_OUT" "PRs dropped:        3 (37.5% of listed)" "and how many were dropped, with the rate"
assert_matches "$RUN_OUT" 'api failure:      2' "split by reason: 2 api failures"
assert_matches "$RUN_OUT" 'empty diff:       1' "split by reason: 1 empty diff"
assert_contains "$RUN_OUT" "!! 37.5% of listed PRs were dropped (threshold: 10%)" "the beneficiary figure carries the drop warning"
assert_contains "$RUN_OUT" "share of the PRs that could be classified (5), not of the 8 listed" "and names both denominators"
assert_not_contains "$RUN_OUT" "Total PRs analyzed" "the old single-number headline is gone"

# --- 2. everything dropped: a collection failure, not a 0% finding -------
gh_stub_activate pr-mix-all-dropped || exit 1
run "$TOOLS_DIR/assess-pr-mix.sh" --repo owner/name --config "$GH_STUB_DIR/pr-mix.conf" --since 2026-07-01
gh_stub_deactivate

assert_status 0 "pr-mix-all-dropped exits 0"
assert_contains "$RUN_OUT" "PRs listed:         2" "both PRs are reported as listed"
assert_contains "$RUN_OUT" "PRs classified:     0" "and none as classified"
assert_contains "$RUN_OUT" "PRs dropped:        2 (100.0% of listed)" "with a 100% drop rate"
assert_contains "$RUN_OUT" "all 2 listed PRs were dropped" "the summary says the sample collapsed"
assert_contains "$RUN_OUT" "do not read it as a zero beneficiary share" "and says explicitly what it is not"
assert_not_contains "$RUN_OUT" "Beneficiary share" "no beneficiary figure is published at all"
assert_not_contains "$RUN_OUT" "No PRs found in range" "and it is not reported as an empty window"

# --- 3. a genuinely empty window stays distinguishable -------------------
gh_stub_activate pr-mix-empty || exit 1
run "$TOOLS_DIR/assess-pr-mix.sh" --repo owner/name --config "$GH_STUB_DIR/pr-mix.conf" --since 2026-07-01
gh_stub_deactivate

assert_status 0 "pr-mix-empty exits 0"
assert_contains "$RUN_OUT" "PRs listed:         0" "nothing was listed"
assert_contains "$RUN_OUT" "No PRs found in range." "and that is reported as an empty window"
assert_not_contains "$RUN_OUT" "PRs dropped" "with no drop lines, because nothing was dropped"
