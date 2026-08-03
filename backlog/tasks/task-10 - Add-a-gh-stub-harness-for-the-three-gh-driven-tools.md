---
id: TASK-10
title: Add a gh stub harness for the three gh-driven tools
status: Done
assignee: []
created_date: '2026-08-03 07:58'
updated_date: '2026-08-03 08:41'
labels: []
milestone: M2 - Test harness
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
- [x] #1 A gh stub on PATH serves canned responses for pr list, pr diff, run list, and run view
- [x] #2 Canned responses are data files, not inline code
- [x] #3 Scenarios cover API failure, empty results, and every conclusion value the tools branch on
- [x] #4 No test requires network access or live credentials
<!-- AC:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
gh stub at tests/stubs/gh dispatching on subcommand and replaying data files from tests/fixtures/gh/<scenario>/, plus tests/lib/gh-stub.sh (PATH and env setup, activation guard) and tests/stubs/sleep (instant sleep that logs the requested duration, so backoff is asserted without waiting).

Canned responses are data files, never inline: pr-list.json, pr-diff/<n>.out|.err, pr-diff/<n>.seq/<attempt>.out|.err for stateful retries, run-list.json, run-list.branch-<b>.json, run-view/<id>.json. A missing run-view file simulates gh exiting 1. Adding a scenario is adding a directory, never editing the stub.

--jq is applied with real jq against the stored JSON, so the tools' actual jq filters are exercised rather than pre-rendered around. An unrecognised flag exits 64, reserved for stub misuse so it can never be mistaken for a simulated gh failure (which uses 1).

Scenario coverage: API failure, rate-limit retry, empty diff, mixed run statuses, the 0001-01-01 timestamp sentinel, null timestamps, every conclusion value the tools branch on, and for the accuracy tool MATCH / FALSE_NEGATIVE / NOISE / unpaired / duplicate-key collision / non-leading match / overlapping patterns. The pr-mix scenario drives 8 PRs with a 37.5% drop rate so the warning path fires, in 0.15s instead of 20s.

THREE FINDINGS WORTH KEEPING:
1. Silent-empty hazard: real gh pr list against a nonexistent repo returns empty at exit 0, so a stub that is not actually on PATH makes assess-pr-mix.sh print 'No PRs found in range' and PASS. The activation helper now asserts gh resolves to the stub. Consequence for TASK-11: an empty-result assertion alone cannot distinguish a working harness from a broken one.
2. .gitignore's *.log rule, added concurrently by TASK-24, would have silently dropped the golden call log from the commit. Renamed to expected-calls.txt. Verified: zero of the 124 test files are ignored.
3. assess-job-timings.sh exit-status asymmetry: for the same 'no jobs with valid timestamps' condition, multi-run mode exits 1 and single-run mode exits 0. Recorded as observed behaviour and explicitly not endorsed, so changing it stays a deliberate act. Filed separately.

Note: CI lints tools/*.sh only, so these three scripts are not yet covered by the workflow. That is TASK-12.
<!-- SECTION:FINAL_SUMMARY:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [x] #1 Run /simplify on the changed code and apply the cleanups it surfaces
- [x] #2 Run /code-review at high effort on the final diff and resolve every finding
<!-- DOD:END -->
