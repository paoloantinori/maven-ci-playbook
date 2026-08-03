#!/usr/bin/env bash
# TASK-15: --json output for assess-pr-mix.sh, emitting the same data the human
# table renders from. The skill's pipeline has agents capture tool output and a
# scoring agent re-read the raw numbers; parsing padded ASCII tables for that is
# fragile, so every tool gains a machine-readable mode carrying exactly the
# fields the table shows.
#
# This case pins assess-pr-mix.sh's contract. It runs the tool with --json
# against the pr-mix-basic fixture and checks the result with jq, so a tool whose
# --json is not valid JSON, or that drops a field the table shows, fails here
# rather than downstream in an agent. The numbers are cross-checked against the
# human golden (expected-pr-mix.txt), which is the drift guard for the table.

# shellcheck source=../lib/assert.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"

# shellcheck source=../lib/gh-stub.sh
. "$TESTS_DIR/lib/gh-stub.sh"

gh_stub_activate pr-mix-basic || exit 1
run "$TOOLS_DIR/assess-pr-mix.sh" --repo owner/name --config "$GH_STUB_DIR/pr-mix.conf" --since 2026-07-01 --json
gh_stub_deactivate

# --json produces valid JSON on stdout and nothing else there.
assert_status 0 "--json exits 0"
assert_empty "$RUN_ERR" "--json prints nothing on stderr"
# jq . exits 0 only on valid JSON.
printf '%s' "$RUN_OUT" | jq . >/dev/null
assert_status 0 "the --json output is valid JSON (jq accepts it)"

# pr-mix-basic: 8 listed, 5 classified (2 HUB_AFFECTED, 1 BENEFICIARY, 1 CI_ONLY,
# 1 NO_UNIT), 3 dropped (2 api, 1 empty). Beneficiary share of classified: 20.0%.
# These are the numbers the human golden prints, so a disagreement here is drift.
listed=$(printf '%s' "$RUN_OUT" | jq -r '.summary.listed')
assert_eq "$listed" "8" "listed is 8 (the full pr-list fixture)"
classified=$(printf '%s' "$RUN_OUT" | jq -r '.summary.classified')
assert_eq "$classified" "5" "classified is 5 (8 listed minus 3 dropped)"

# BENEFICIARY is the headline Step 4 of the skill reads; pin it explicitly.
ben=$(printf '%s' "$RUN_OUT" | jq -r '.summary.counts.beneficiary')
assert_eq "$ben" "1" "beneficiary count is 1 (the avro serde PR)"
hub=$(printf '%s' "$RUN_OUT" | jq -r '.summary.counts.hub_affected')
assert_eq "$hub" "2" "hub_affected is 2 (#101 and the retried #108)"
ci=$(printf '%s' "$RUN_OUT" | jq -r '.summary.counts.ci_only')
assert_eq "$ci" "1" "ci_only is 1 (the workflow bump)"
no_unit=$(printf '%s' "$RUN_OUT" | jq -r '.summary.counts.no_unit')
assert_eq "$no_unit" "1" "no_unit is 1 (the docs PR)"

# The drop counts and their reasons. Drops are not a classification bucket:
# they are absences of data, reported separately so the sample cannot shrink
# silently.
dropped_total=$(printf '%s' "$RUN_OUT" | jq -r '.summary.dropped.total')
assert_eq "$dropped_total" "3" "3 PRs dropped total"
dropped_api=$(printf '%s' "$RUN_OUT" | jq -r '.summary.dropped.api')
assert_eq "$dropped_api" "2" "2 dropped to api failure (a 404 and a sustained 403)"
dropped_empty=$(printf '%s' "$RUN_OUT" | jq -r '.summary.dropped.empty')
assert_eq "$dropped_empty" "1" "1 dropped to empty diff"

# The beneficiary share is the ceiling the playbook's adoption table reads
# against, so it must round-trip to one decimal exactly as the human line prints.
ben_share=$(printf '%s' "$RUN_OUT" | jq -r '.summary.beneficiary_share')
assert_eq "$ben_share" "20.0" "beneficiary share matches the table's 20.0%"

# The per-PR array carries one entry per listed PR (8), including the dropped
# ones, mirroring the human table which prints DROPPED(api)/EMPTY_DIFF rows.
prs_len=$(printf '%s' "$RUN_OUT" | jq '.prs | length')
assert_eq "$prs_len" "8" "one prs entry per listed PR, drops included"

# Spot-check a classification the human golden prints, so a JSON/table label
# disagreement is caught here.
ben_pr=$(printf '%s' "$RUN_OUT" | jq -r '.prs[] | select(.pr=="#102").classification')
assert_eq "$ben_pr" "BENEFICIARY" "#102 is BENEFICIARY (serdes, outside hub closure)"
hub_pr=$(printf '%s' "$RUN_OUT" | jq -r '.prs[] | select(.pr=="#101").classification')
assert_eq "$hub_pr" "HUB_AFFECTED" "#101 is HUB_AFFECTED (app/, in hub closure)"
drop_pr=$(printf '%s' "$RUN_OUT" | jq -r '.prs[] | select(.pr=="#106").classification')
assert_eq "$drop_pr" "DROPPED(api)" "#106 is DROPPED(api), not omitted"
empty_pr=$(printf '%s' "$RUN_OUT" | jq -r '.prs[] | select(.pr=="#105").classification')
assert_eq "$empty_pr" "EMPTY_DIFF" "#105 is EMPTY_DIFF"

# --json and the human table carry the same numbers. This is the drift guard:
# if --json and the table ever disagree, one of them is wrong.
gh_stub_activate pr-mix-basic || exit 1
run "$TOOLS_DIR/assess-pr-mix.sh" --repo owner/name --config "$GH_STUB_DIR/pr-mix.conf" --since 2026-07-01
gh_stub_deactivate
assert_contains "$RUN_OUT" "Beneficiary:   1 (20.0%" "the table agrees on the beneficiary count and share"
assert_contains "$RUN_OUT" "PRs classified:     5" "the table agrees on the classified total"

_assert_finish
