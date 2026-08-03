---
id: TASK-8
title: >-
  Extract the shared gh run-scan loop used by assess-job-timings.sh and
  assess-experiment-accuracy.sh
status: Done
assignee: []
created_date: '2026-08-03 07:58'
updated_date: '2026-08-03 08:46'
labels: []
milestone: M1 - Trustworthy measurements
dependencies: []
priority: low
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
assess-job-timings.sh and assess-experiment-accuracy.sh contain the same run-scanning sequence, duplicated near-verbatim: the same JQ_FILTER selecting success/failure conclusions, the same branch on whether --branch was supplied, the same empty-result guard, the same mktemp plus trap, and the same `for run_id in $RUN_IDS` loop calling `gh run view ... 2>/dev/null >> tmpfile || true`.

The duplication is why the --runs semantics task has to fix the same defect twice, and it will keep forcing paired edits (retry/backoff, caching, --json output are all on this backlog and all touch this loop in both files).

There is a second, related cost: running both tools against the same window fetches the same run data from the API twice, with no shared cache.

Fix direction: extract a tools/lib/gh-runs.sh sourced by both, exposing a function that takes repo, workflow, limit, and optional branch and emits TSV rows. Keep each tool standalone-executable (a single `source "$(dirname "$0")/lib/gh-runs.sh"` is acceptable; a vendored copy is not). Consider an opt-in on-disk cache keyed by run id, since run data for a completed run is immutable.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 A single shared helper implements run listing and per-run job fetching
- [x] #2 Both tools source the helper rather than carrying their own copy
- [x] #3 Both tools remain directly executable from a checkout with no install step
- [x] #4 An optional cache keyed by run id avoids refetching immutable completed-run data
<!-- AC:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
tools/lib/gh-runs.sh, sourced by both tools relative to their own location so a checkout runs with no install step. Four functions returning results in globals. Opt-in cache via GH_RUNS_CACHE_DIR keyed by repo, run id and view; verified cold 4 fetches, warm 1 (the always-failing run is correctly never cached), output identical.

The agent deliberately did NOT unify the two jq views into one raw projection, and explained why: the multi-run empty guard fires precisely because jq filters invalid jobs out server-side, so moving that filter into Python would silently convert an exit-1 into an exit-0 empty table. Keeping the projection in jq also keeps a real jq binary off the dependency list.

Also folded in the forwarded fix: both headers now read 'Requires: gh, python3'. Confirmed no tool invokes a jq binary; every use is gh --jq.

Verified by orchestrator: bash -n and shellcheck clean at default severity across tools/ and tools/lib/, and clean under shellcheck -x which follows the source directive.

OPEN, and TASK-12 must handle it: .github/workflows/ci.yml globs tools/*.sh for both bash -n and shellcheck, which EXCLUDES tools/lib/*.sh. The new shared helper is currently unlinted by CI.
<!-- SECTION:FINAL_SUMMARY:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [x] #1 Run /simplify on the changed code and apply the cleanups it surfaces
- [ ] #2 Run /code-review at high effort on the final diff and resolve every finding
<!-- DOD:END -->
