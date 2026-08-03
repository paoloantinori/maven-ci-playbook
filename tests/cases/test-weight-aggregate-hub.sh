#!/usr/bin/env bash
# TASK-39: assess-test-weight.sh reported a false hub when the top row was an
# aggregate over many modules. The tool counts test files recursively under each
# top-level directory, so a directory spanning many modules produces a SUM, not a
# module. The hub verdict then described something that did not exist.
#
# Measured on real reactors (Camel components/ over 495 POMs at 68.4%, Quarkus
# extensions/ over 921 POMs at 57.2%), both flagged hub-dominated when neither
# reactor had a hub. That error runs in the expensive direction: it tells a
# maintainer module-level skipping has a low ceiling when it may have a high one.
# Quarkus is the paradigm case where affected-module detection genuinely pays.
#
# The fix: when a flagged row aggregates more than one module, the verdict says
# AGGREGATE (not HUB), reports the largest single member alongside the aggregate
# share, and does not emit the "low ceiling" hub verdict. The two branches that
# can produce a summed row are both covered: a pom-bearing aggregator
# (aggregate-pom, the Camel shape) and a pure category directory
# (aggregate-category, the Quarkus shape).

# shellcheck source=../lib/assert.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"

# ---- Pom-bearing aggregator (Camel components/ shape) ----------------------
# components holds 60.0% (6 of 10) across three members of 2 files each; the
# largest member is 20.0%, so no single module clears the 40% line. core is
# exactly 40.0%, which is ">= threshold" false, so it is not flagged either.
AGG_POM="$MAVEN_FIXTURES/aggregate-pom"

run "$TOOLS_DIR/assess-test-weight.sh" "$AGG_POM"
assert_status 0 "the aggregate-pom run exits 0"
assert_contains "$RUN_OUT" "components                            6    60.0%" \
  "the aggregate row keeps its summed share in the table"
assert_not_contains "$RUN_OUT" "HUB: components" \
  "an aggregate is never reported as HUB"
assert_contains "$RUN_OUT" "AGGREGATE: components" \
  "the aggregate verdict is labelled AGGREGATE"
assert_not_contains "$RUN_OUT" "low ceiling" \
  "no false 'low ceiling' hub verdict is emitted for an aggregate"
# The largest member is reported. All three members tie at 2 files; the tool
# must name one of them rather than silence. Assert the diagnostic structure.
assert_matches "$RUN_OUT" "largest member[^$]*20\.0%" \
  "the largest single member and its share are reported"

# A threshold low enough that a single member would clear it still does not turn
# the aggregate into a HUB: the aggregate verdict is about the row being a sum,
# not about its magnitude. (A real member-level hub, if wanted, is a separate
# question this tool does not answer.)
run "$TOOLS_DIR/assess-test-weight.sh" "$AGG_POM" --hub-threshold 15
assert_status 0 "the low-threshold aggregate run exits 0"
assert_not_contains "$RUN_OUT" "HUB: components" \
  "the aggregate stays AGGREGATE even when a member would clear a low threshold"

# ---- Pure category directory (Quarkus extensions/ shape) -------------------
# extensions holds 60.0% (6 of 10) across three nested members (extensions/
# foo/alpha, extensions/bar/beta, extensions/baz/gamma), no own pom.xml. Same
# summed-row defect reached through the category branch.
AGG_CAT="$MAVEN_FIXTURES/aggregate-category"

run "$TOOLS_DIR/assess-test-weight.sh" "$AGG_CAT"
assert_status 0 "the aggregate-category run exits 0"
assert_contains "$RUN_OUT" "extensions                            6    60.0%" \
  "the category aggregate row keeps its summed share"
assert_not_contains "$RUN_OUT" "HUB: extensions" \
  "a pure-category aggregate is never reported as HUB"
assert_contains "$RUN_OUT" "AGGREGATE: extensions" \
  "the category aggregate verdict is labelled AGGREGATE"
assert_not_contains "$RUN_OUT" "low ceiling" \
  "no false hub verdict for the category aggregate either"
assert_matches "$RUN_OUT" "largest member[^$]*20\.0%" \
  "the largest member is reported for the category aggregate too"

# ---- Control: a genuine single-module hub still flags as HUB ---------------
# Without this, every assertion above could be satisfied by a tool that simply
# never emits HUB. nested-category's 'app' is one module (one pom.xml) holding
# 62.5%, so it is a real hub and must still be flagged.
NC="$MAVEN_FIXTURES/nested-category"
run "$TOOLS_DIR/assess-test-weight.sh" "$NC"
assert_status 0 "the nested-category control run exits 0"
assert_contains "$RUN_OUT" "HUB: app holds 62.5%" \
  "a genuine single-module hub is still reported as HUB"
assert_not_contains "$RUN_OUT" "AGGREGATE: app" \
  "a single module is never mislabelled AGGREGATE"

_assert_finish
