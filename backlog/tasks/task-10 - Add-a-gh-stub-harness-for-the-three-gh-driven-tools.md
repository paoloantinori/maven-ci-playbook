---
id: TASK-10
title: Add a gh stub harness for the three gh-driven tools
milestone: M2 - Test harness
status: To Do
assignee: []
created_date: '2026-08-03 07:58'
labels: []
dependencies: []
priority: high
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Three of the four tools (assess-pr-mix.sh, assess-job-timings.sh, assess-experiment-accuracy.sh) do all their work through `gh`, so none of them can be tested without either network access, a real repository, and live credentials, or a stub.

A stub is straightforward: a `gh` script placed first on PATH that dispatches on its arguments and replays canned JSON or TSV from files. This was prototyped during the assessment and took a few lines to reproduce the assess-pr-mix.sh sample-shrink bug.

The harness needs to cover, at minimum:
- gh pr list returning a fixed PR set
- gh pr diff returning a per-PR file list, a non-zero exit (rate limit), and an empty diff
- gh run list returning a mix of completed, in-progress and cancelled runs
- gh run view returning jobs with valid timestamps, with the 0001-01-01 sentinel, with null timestamps, and with each conclusion value the tools branch on

Canned responses should live next to the fixtures as data files, not be inlined in the stub, so a new scenario is a new file rather than a new code path.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 A gh stub on PATH serves canned responses for pr list, pr diff, run list, and run view
- [ ] #2 Canned responses are data files, not inline code
- [ ] #3 Scenarios cover API failure, empty results, and every conclusion value the tools branch on
- [ ] #4 No test requires network access or live credentials
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [ ] #1 Run /simplify on the changed code and apply the cleanups it surfaces
- [ ] #2 Run /code-review at high effort on the final diff and resolve every finding
<!-- DOD:END -->
