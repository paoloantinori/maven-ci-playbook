#!/usr/bin/env bash
# TASK-15: --json output for assess-dependency-closure.sh, emitting the same
# data the human report renders from. The skill's pipeline has agents capture
# tool output and a scoring agent re-read the raw numbers; parsing padded ASCII
# tables for that is fragile, so every tool gains a machine-readable mode
# carrying exactly the fields the report shows.
#
# This case pins assess-dependency-closure.sh's contract. It runs the tool with
# --json against the flat fixture (whose stub POMs build offline under Maven)
# and checks the result with jq, so a tool whose --json is not valid JSON, or
# that drops a field the report shows, fails here rather than downstream.
#
# The flat fixture's stub POMs declare no inter-module dependencies, so the hub
# (core) has an empty closure: 0 direct, 0 transitive, closure size 1 (the hub
# itself), 1/4 = 25.0% of the 4-module default reactor. These are the same
# numbers the human report prints, so a cross-check against the report output is
# the regression guard for drift.

# shellcheck source=../lib/assert.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"

FLAT="$MAVEN_FIXTURES/flat"

# --json produces valid JSON on stdout and nothing else there. Stderr carries
# only the Maven progress lines ("Running: ..."), never the report body: the
# contract is that stdout is pure JSON, not that stderr is empty (this tool
# invokes Maven, which is noisy).
run "$TOOLS_DIR/assess-dependency-closure.sh" "$FLAT" --hub core --json
assert_status 0 "--json exits 0"
assert_not_contains "$RUN_OUT" "Dependency closure (Measurement 2)" \
  "the human report header is not on stdout under --json"
assert_not_contains "$RUN_ERR" "=== 1. Direct dependencies" \
  "the human report body is not relocated to stderr under --json"
# jq . exits 0 only on valid JSON.
printf '%s' "$RUN_OUT" | jq . >/dev/null
assert_status 0 "the --json output is valid JSON (jq accepts it)"

# The flat fixture has a 4-module default reactor and no inter-module deps, so
# core's closure is just itself. The numbers are the same ones the human report
# shows, so a cross-check against the report output is the regression guard.
hub=$(printf '%s' "$RUN_OUT" | jq -r '.hub_module')
assert_eq "$hub" "core" "the hub module name is reported"
reactor=$(printf '%s' "$RUN_OUT" | jq -r '.default_reactor_modules')
assert_eq "$reactor" "4" "default reactor has 4 modules (core, api, util, root)"
closure=$(printf '%s' "$RUN_OUT" | jq -r '.closure_size')
assert_eq "$closure" "1" "closure size is 1 (the hub itself, 0 dependencies)"

# The three member lists the report splits into sections 1-3. Empty here because
# the stub POMs declare no dependencies, but the keys must exist as arrays so a
# caller iterating them does not have to distinguish "none" from "missing".
dc=$(printf '%s' "$RUN_OUT" | jq '.direct_compile | length')
assert_eq "$dc" "0" "no direct compile-scope members in the flat fixture"
dt=$(printf '%s' "$RUN_OUT" | jq '.direct_test | length')
assert_eq "$dt" "0" "no direct test-scope members in the flat fixture"
tr=$(printf '%s' "$RUN_OUT" | jq '.transitive | length')
assert_eq "$tr" "0" "no transitive members in the flat fixture"

# The fraction the playbook uses to decide adoption. Matches the report's
# "Closure as a fraction of the default reactor: 1/4 = 25.0%" line.
frac=$(printf '%s' "$RUN_OUT" | jq -r '.closure_fraction_of_default_reactor.percent')
assert_eq "$frac" "25.0" "closure is 25.0% of the default reactor (1/4)"

# --json and the human report carry the same numbers. This is the drift guard:
# if --json and the report ever disagree, one of them is wrong.
run "$TOOLS_DIR/assess-dependency-closure.sh" "$FLAT" --hub core
assert_contains "$RUN_OUT" "Default reactor:    4 modules" "the report agrees on the reactor size"
assert_contains "$RUN_OUT" "Closure members: 1  (0 dependencies + the hub itself)" \
  "the report agrees on the closure size"
assert_contains "$RUN_OUT" "1/4 = 25.0%" "the report agrees on the fraction"

_assert_finish
