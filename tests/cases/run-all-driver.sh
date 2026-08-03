#!/usr/bin/env bash
# TASK-16: assess-all.sh runs all four measurements in dependency order, threads
# each into the next, and emits the skill's Step 6 report skeleton with the
# measured sections filled and the verdict sections left empty. This case runs
# the driver end-to-end against the flat fixture and the full-reactor gh stub
# scenario (which serves pr-list/pr-diff for Measurement 3 and run-list/run-view
# for Measurement 4), so the whole chain is exercised with no network.

# shellcheck source=../lib/assert.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"
# shellcheck source=../lib/gh-stub.sh
. "$TESTS_DIR/lib/gh-stub.sh"

FLAT="$MAVEN_FIXTURES/flat"

gh_stub_activate full-reactor || exit 1
run "$TOOLS_DIR/assess-all.sh" "$FLAT" --repo owner/name --workflow verify.yaml \
  --since 2026-07-01 --runs 6 --java-patterns 'core/|api/' --ci-patterns '\.github/workflows/'
gh_stub_deactivate

assert_status 0 "the driver exits 0 when all four measurements succeed"

# AC #2: the report matches the Step 6 contract. All four measured sections
# present, plus the verdict section.
assert_contains "$RUN_OUT" "# CI assessment report" "the report has a title"
assert_contains "$RUN_OUT" "### 1. Test-weight distribution" "section 1 present"
assert_contains "$RUN_OUT" "### 2. Dependency closure shape" "section 2 present"
assert_contains "$RUN_OUT" "### 3. PR mix" "section 3 present"
assert_contains "$RUN_OUT" "### 4. Job timing variance" "section 4 present"
assert_contains "$RUN_OUT" "## Verdicts and recommendations" "the verdict section is present"

# AC #1: each measurement threaded into the next. M2 used the hub M1 flagged
# (core); M3 used the config M2 emitted (its HUB_CLOSURE_PATTERNS derives from
# core's closure). The PR classified HUB_AFFECTED (#201, touching core/) is the
# proof the threading worked: it could only be HUB_AFFECTED if the generated
# HUB_CLOSURE_PATTERNS matched core/, which only happens if M1's hub reached M2.
assert_contains "$RUN_OUT" '"hub_module": "core"' "M2 used core, the hub M1 flagged"
assert_contains "$RUN_OUT" '"classification": "HUB_AFFECTED"' "M3 classified a hub-closure PR, so M2's config reached M3"

# AC #3: the driver never invents a verdict. The recommendations table is empty
# with a pointer to the skill, not a scored verdict.
assert_contains "$RUN_OUT" "(empty) -- complete via" "the recommendations table is left empty"
assert_not_contains "$RUN_OUT" "ADOPT" "the driver does not invent an ADOPT verdict"
assert_not_contains "$RUN_OUT" "DISQUALIFIED" "the driver does not invent a DISQUALIFIED verdict"
# The disclaimer text mentions "confidence scores" to say they are left empty,
# so the bare word appears; what must NOT appear is an actual numeric score line
# the skill's report contract uses (e.g. "confidence: 75" or a scored table row).
assert_not_contains "$RUN_OUT" "confidence: " "the driver emits no numeric confidence score"

# AC #4: honest degradation. With the path-filter flags omitted, M3 cannot run
# (the generated config carries invalid placeholders pr-mix refuses), and the
# report must say so rather than look complete.
gh_stub_activate full-reactor || exit 1
run "$TOOLS_DIR/assess-all.sh" "$FLAT" --repo owner/name --workflow verify.yaml \
  --since 2026-07-01 --runs 6
gh_stub_deactivate
assert_status 0 "the driver still exits 0 when M3 degrades"
assert_contains "$RUN_OUT" "### 3. PR mix" "M3's section is still present"
assert_contains "$RUN_OUT" "Not measured" "M3 is honestly marked not measured"
assert_contains "$RUN_OUT" "JAVA_PATTERNS" "and the reason names the missing input"

_assert_finish
