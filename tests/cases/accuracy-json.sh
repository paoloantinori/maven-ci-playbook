#!/usr/bin/env bash
# TASK-15: --json output for assess-experiment-accuracy.sh, emitting the same
# data the human aggregate renders from. The skill's pipeline has agents capture
# tool output and a scoring agent re-read the raw numbers; parsing padded ASCII
# tables for that is fragile, so every tool gains a machine-readable mode carrying
# exactly the fields the table shows.
#
# This case pins assess-experiment-accuracy.sh's contract. It runs the tool with
# --json against the accuracy-pairing fixture (the same scenario
# gh-tool-goldens.sh uses) and checks the result with jq, so a tool whose --json
# is not valid JSON, or that drops a field the aggregate shows, fails here rather
# than downstream in an agent. The numbers are cross-checked against
# expected-accuracy.txt, the byte-exact golden for the human output: the two
# views must agree.

# shellcheck source=../lib/assert.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"

# shellcheck source=../lib/gh-stub.sh
. "$TESTS_DIR/lib/gh-stub.sh"

# --json against the pairing scenario produces valid JSON on stdout and nothing
# else there. Same args gh-tool-goldens.sh uses, so the two cases exercise the
# same fixture the golden pins.
gh_stub_activate accuracy-pairing || exit 1
run "$TOOLS_DIR/assess-experiment-accuracy.sh" --repo owner/name --workflow verify.yaml \
  --control-pattern 'Unit Tests / ' --shadow-pattern 'Unit Tests \(Scalpel\) / ' --runs 5 --json
gh_stub_deactivate
assert_status 0 "--json exits 0"
assert_empty "$RUN_ERR" "--json prints nothing on stderr"
# jq . exits 0 only on valid JSON.
printf '%s' "$RUN_OUT" | jq . >/dev/null
assert_status 0 "the --json output is valid JSON (jq accepts it)"

# The aggregate's run counts. expected-accuracy.txt pins:
#   Runs sampled: 4, with pairs: 3, skipped (no pairs): 1.
runs_sampled=$(printf '%s' "$RUN_OUT" | jq -r '.runs_sampled')
assert_eq "$runs_sampled" "4" "runs_sampled is 4 (golden: 4)"
runs_with_pairs=$(printf '%s' "$RUN_OUT" | jq -r '.runs_with_pairs')
assert_eq "$runs_with_pairs" "3" "runs_with_pairs is 3 (golden: 3)"
runs_skipped=$(printf '%s' "$RUN_OUT" | jq -r '.runs_skipped')
assert_eq "$runs_skipped" "1" "runs_skipped is 1 (golden: 1)"

# The pair bucket counts. expected-accuracy.txt pins:
#   Total pairs: 5, MATCH: 3, FALSE_NEGATIVE: 1, NOISE: 1.
total_pairs=$(printf '%s' "$RUN_OUT" | jq -r '.total_pairs')
assert_eq "$total_pairs" "5" "total_pairs is 5 (golden: 5)"
match=$(printf '%s' "$RUN_OUT" | jq -r '.match')
assert_eq "$match" "3" "match is 3 (golden: MATCH 3)"
false_neg=$(printf '%s' "$RUN_OUT" | jq -r '.false_negative')
assert_eq "$false_neg" "1" "false_negative is 1 (golden: FALSE_NEGATIVE 1)"
noise=$(printf '%s' "$RUN_OUT" | jq -r '.noise')
assert_eq "$noise" "1" "noise is 1 (golden: NOISE 1)"

# The rates the aggregate prints, as numbers. expected-accuracy.txt pins:
#   false-negative rate: 20.0%, noise rate: 20.0%.
fn_rate=$(printf '%s' "$RUN_OUT" | jq -r '.false_negative_rate_pct')
assert_eq "$fn_rate" "20.0" "false_negative_rate_pct is 20.0 (golden: 20.0%)"
noise_rate=$(printf '%s' "$RUN_OUT" | jq -r '.noise_rate_pct')
assert_eq "$noise_rate" "20.0" "noise_rate_pct is 20.0 (golden: 20.0%)"

# The pairing scenario emits exactly one invariant warning (the duplicate
# control key 'dup' in run 6003). The human output prints it; the JSON carries
# it so an agent can surface it without parsing prose.
warn_len=$(printf '%s' "$RUN_OUT" | jq '.warnings | length')
assert_eq "$warn_len" "1" "one invariant warning (golden: 1)"
assert_contains "$(printf '%s' "$RUN_OUT" | jq -r '.warnings[0]')" "run 6003" \
  "the warning names the conflicted run"

# --json and the human aggregate carry the same numbers. This is the drift
# guard: if --json and the table ever disagree, one of them is wrong. Runs the
# tool without --json against the same fixture and checks the aggregate lines.
gh_stub_activate accuracy-pairing || exit 1
run "$TOOLS_DIR/assess-experiment-accuracy.sh" --repo owner/name --workflow verify.yaml \
  --control-pattern 'Unit Tests / ' --shadow-pattern 'Unit Tests \(Scalpel\) / ' --runs 5
gh_stub_deactivate
assert_contains "$RUN_OUT" "Total pairs:          5" "the table agrees on total pairs"
assert_contains "$RUN_OUT" "FALSE_NEGATIVE:     1" "the table agrees on false negatives"
assert_contains "$RUN_OUT" "false-negative rate: 20.0%" "the table agrees on the rate"

_assert_finish
