---
id: TASK-29
title: >-
  Resolve assess-job-timings.sh exit-status asymmetry between single-run and
  multi-run mode
milestone: M1 - Trustworthy measurements
status: Done
assignee: []
created_date: '2026-08-03 08:42'
labels: []
dependencies: []
priority: medium
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Found while building the gh stub harness (TASK-10) and recorded in tests/fixtures/gh/runs-no-timestamps/README.md as observed behaviour, explicitly not endorsed, so that changing it stays a deliberate act rather than an accident.

For the SAME condition (no jobs with valid start/complete timestamps), tools/assess-job-timings.sh exits 1 in multi-run mode and 0 in single-run mode. Single-run mode prints 'No jobs with valid start/complete timestamps found (all skipped or still running).' from inside its Python block and calls sys.exit(0); multi-run mode prints to stderr and exits 1.

That matters for a tool whose output feeds an adoption decision and which may be run from a script: a caller checking exit status gets a different answer for the same underlying condition depending on which flag it passed. Whichever behaviour is right, both modes should agree.

Decide which is correct and make them consistent. The argument for exit 0 is that finding no valid timestamps is a true and successfully-computed answer about the runs examined. The argument for exit 1 is that it is a data-collection failure indistinguishable from success, which is the same class as the gh-pr-list defect fixed under TASK-28 (a failed listing reported as an empty window at exit 0). Prefer the second reading unless there is a concrete reason not to, and say which you chose and why.

Note the gh stub harness in tests/ already has a scenario covering this exact condition, so the change is cheap to verify.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Both modes return the same exit status for the same no-valid-timestamps condition
- [ ] #2 The chosen behaviour and its reasoning are documented in the script header
- [ ] #3 The tests/fixtures/gh/runs-no-timestamps README is updated from observed-not-endorsed to the decided behaviour
- [ ] #4 A regression test asserts the exit status in both modes
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [ ] #1 Run /simplify on the changed code and apply the cleanups it surfaces
- [ ] #2 Run /code-review at high effort on the final diff and resolve every finding
<!-- DOD:END -->

## Final Summary
Landed. Both modes now exit 1 on stderr for the no-valid-timestamps condition; the fixture README and golden test moved from observed-not-endorsed to endorsed.
