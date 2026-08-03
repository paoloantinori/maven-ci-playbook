---
id: TASK-8
title: >-
  Extract the shared gh run-scan loop used by assess-job-timings.sh and
  assess-experiment-accuracy.sh
milestone: M1 - Trustworthy measurements
status: To Do
assignee: []
created_date: '2026-08-03 07:58'
labels: []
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
- [ ] #1 A single shared helper implements run listing and per-run job fetching
- [ ] #2 Both tools source the helper rather than carrying their own copy
- [ ] #3 Both tools remain directly executable from a checkout with no install step
- [ ] #4 An optional cache keyed by run id avoids refetching immutable completed-run data
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [ ] #1 Run /simplify on the changed code and apply the cleanups it surfaces
- [ ] #2 Run /code-review at high effort on the final diff and resolve every finding
<!-- DOD:END -->
