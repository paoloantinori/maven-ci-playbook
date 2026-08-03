#!/usr/bin/env bash
# TASK-15: --json output for assess-test-weight.sh, emitting the same data the
# human table renders from. The skill's pipeline has agents capture tool output
# and a scoring agent re-read the raw numbers; parsing padded ASCII tables for
# that is fragile, so every tool gains a machine-readable mode carrying exactly
# the fields the table shows.
#
# This case pins assess-test-weight.sh's contract. It runs the tool with --json
# against the flat fixture and checks the result with jq, so a tool whose --json
# is not valid JSON, or that drops a field the table shows, fails here rather
# than downstream in an agent.

# shellcheck source=../lib/assert.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"

FLAT="$MAVEN_FIXTURES/flat"

# --json produces valid JSON on stdout and nothing else there.
run "$TOOLS_DIR/assess-test-weight.sh" "$FLAT" --json
assert_status 0 "--json exits 0"
assert_empty "$RUN_ERR" "--json prints nothing on stderr"
# jq . exits 0 only on valid JSON.
printf '%s' "$RUN_OUT" | jq . >/dev/null
assert_status 0 "the --json output is valid JSON (jq accepts it)"

# The flat fixture: core 3 files 50.0%, util 2 files 33.3%, api 1 file 16.7%,
# docs 0 (no row). Total 6. The numbers are the same ones the human table shows,
# so a cross-check against the table output is the regression guard for drift.
total=$(printf '%s' "$RUN_OUT" | jq -r '.total')
assert_eq "$total" "6" "total is 6 (core 3 + util 2 + api 1)"
thr=$(printf '%s' "$RUN_OUT" | jq -r '.hub_threshold')
assert_eq "$thr" "40" "the default hub threshold (40) is reported"

# Three module rows, sorted as the table sorts them (descending by files).
names=$(printf '%s' "$RUN_OUT" | jq -r '.modules[].name' | paste -sd,)
assert_eq "$names" "core,util,api" "three modules in descending file order"
core=$(printf '%s' "$RUN_OUT" | jq -r '.modules[] | select(.name=="core").files')
assert_eq "$core" "3" "core's raw file count is present"
core_share=$(printf '%s' "$RUN_OUT" | jq -r '.modules[] | select(.name=="core").share')
assert_eq "$core_share" "50.0" "core's share matches the table's 50.0%"

# At the default 40% threshold, core (50.0%) is the single hub. The hub entry
# carries the same share the table's HUB: line prints, so the two outputs cannot
# disagree on the verdict.
hubs=$(printf '%s' "$RUN_OUT" | jq -r '.hubs[].name' | paste -sd,)
assert_eq "$hubs" "core" "core is the only hub at the 40% threshold"
hub_share=$(printf '%s' "$RUN_OUT" | jq -r '.hubs[] | select(.name=="core").share')
assert_eq "$hub_share" "50.0" "the hub share matches the table"

# --json and the human table carry the same numbers. This is the drift guard:
# if --json and the table ever disagree, one of them is wrong.
run "$TOOLS_DIR/assess-test-weight.sh" "$FLAT"
assert_contains "$RUN_OUT" "Total test files: 6" "the table agrees on the total"
assert_contains "$RUN_OUT" "HUB: core holds 50.0%" "the table agrees on the hub"

# A threshold that clears nothing yields an empty hubs array, not a missing key
# or null: a caller iterating .hubs must not distinguish "no hub" from "error".
run "$TOOLS_DIR/assess-test-weight.sh" "$FLAT" --json --hub-threshold 90
assert_status 0 "a high-threshold --json run still exits 0"
hub_len=$(printf '%s' "$RUN_OUT" | jq '.hubs | length')
assert_eq "$hub_len" "0" "no hub at 90% gives an empty array"

_assert_finish
