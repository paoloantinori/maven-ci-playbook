#!/usr/bin/env bash
# TASK-15: --json output for assess-job-timings.sh, emitting the same data the
# human multi-run table renders from. The skill's pipeline has agents capture
# tool output and a scoring agent re-read the raw numbers; parsing padded ASCII
# tables for that is fragile, so every tool gains a machine-readable mode
# carrying exactly the fields the table shows.
#
# This case pins assess-job-timings.sh's contract. It runs the tool with --json
# against the timings-basic fixture (the same scenario gh-tool-goldens uses for
# the multi-run table) and checks the result with jq, so a tool whose --json is
# not valid JSON, or that drops a field the table shows, fails here rather than
# downstream in an agent.

# shellcheck source=../lib/assert.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"

# shellcheck source=../lib/gh-stub.sh
. "$TESTS_DIR/lib/gh-stub.sh"

# --- multi-run --json ----------------------------------------------------
gh_stub_activate timings-basic || exit 1
run "$TOOLS_DIR/assess-job-timings.sh" --repo owner/name --workflow verify.yaml --runs 6 --json
gh_stub_deactivate
assert_status 0 "--json exits 0"
assert_empty "$RUN_ERR" "--json prints nothing on stderr"
# jq . exits 0 only on valid JSON.
printf '%s' "$RUN_OUT" | jq . >/dev/null
assert_status 0 "the --json output is valid JSON (jq accepts it)"

# Run-level metadata: the tool sampled 3 completed runs of the 6 listed (the
# timings-basic fixture has 6 runs, 3 completed). These are the same numbers the
# human table's scope block prints, so the two outputs cannot disagree.
mode=$(printf '%s' "$RUN_OUT" | jq -r '.mode')
assert_eq "$mode" "multi" "mode is multi for --runs"
asked=$(printf '%s' "$RUN_OUT" | jq -r '.runs_asked')
assert_eq "$asked" "6" "runs_asked is the --runs value"
sampled=$(printf '%s' "$RUN_OUT" | jq -r '.runs_sampled')
assert_eq "$sampled" "3" "runs_sampled matches the scope block's 3"

# The jobs array carries one row per job the table prints, sorted the same way
# (descending by mean). Each row has the six fields the table columns show.
jobs_len=$(printf '%s' "$RUN_OUT" | jq '.jobs | length')
assert_eq "$jobs_len" "4" "four jobs, matching the four table rows"
names=$(printf '%s' "$RUN_OUT" | jq -r '.jobs[].name' | paste -sd,)
assert_eq "$names" "Unit Tests / app,Build,Failing Job,Cancelled Job" \
  "jobs in descending mean order, same as the table"

# A known job's stats are numbers (not formatted strings), so a machine reader
# can compare them. "Build" has mean 5m30s=330s, min 5m00s=300s, max 6m00s=360s,
# stddev 0m30s=30s, n=2. These are the same numbers the table renders as XmYYs.
# Compared with jq arithmetic (==, not string eq) so a float 330.0 and int 330
# both match the expected seconds.
build_n=$(printf '%s' "$RUN_OUT" | jq -r '.jobs[] | select(.name=="Build").n')
assert_eq "$build_n" "2" "Build n is 2"
build_mean=$(printf '%s' "$RUN_OUT" | jq '.jobs[] | select(.name=="Build").mean == 330')
assert_eq "$build_mean" "true" "Build mean is 330s (5m30s), raw seconds not formatted"
build_min=$(printf '%s' "$RUN_OUT" | jq '.jobs[] | select(.name=="Build").min == 300')
assert_eq "$build_min" "true" "Build min is 300s (5m00s)"
build_max=$(printf '%s' "$RUN_OUT" | jq '.jobs[] | select(.name=="Build").max == 360')
assert_eq "$build_max" "true" "Build max is 360s (6m00s)"
build_std=$(printf '%s' "$RUN_OUT" | jq '.jobs[] | select(.name=="Build").stddev == 30')
assert_eq "$build_std" "true" "Build stddev is 30s (0m30s)"

# Every duration field across every job is a JSON number, not a string: a caller
# doing jq arithmetic on .mean must not hit a tonumber error.
bad=$(printf '%s' "$RUN_OUT" | jq -r '[.jobs[] | .mean,.min,.max,.stddev,.n | type == "number"] | all | not')
assert_eq "$bad" "false" "all duration fields are JSON numbers"

# --json and the human table carry the same numbers. This is the drift guard:
# if --json and the table ever disagree, one of them is wrong. The golden in
# gh-tool-goldens pins the table byte-for-byte; this check pins the cross-check.
gh_stub_activate timings-basic || exit 1
run "$TOOLS_DIR/assess-job-timings.sh" --repo owner/name --workflow verify.yaml --runs 6
gh_stub_deactivate
assert_contains "$RUN_OUT" "Runs sampled:   3" "the table agrees on runs_sampled"
assert_contains "$RUN_OUT" "Build                                            2     5m30s" \
  "the table agrees on Build's mean"

_assert_finish
