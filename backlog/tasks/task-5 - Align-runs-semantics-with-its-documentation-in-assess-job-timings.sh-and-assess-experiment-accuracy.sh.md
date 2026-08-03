---
id: TASK-5
title: >-
  Align --runs semantics with its documentation in assess-job-timings.sh and
  assess-experiment-accuracy.sh
status: Done
assignee: []
created_date: '2026-08-03 07:58'
updated_date: '2026-08-03 08:46'
labels: []
milestone: M1 - Trustworthy measurements
dependencies: []
priority: medium
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
assess-job-timings.sh's header documents --runs N as "Scans the N latest completed runs of the workflow". The implementation calls `gh run list --limit "$RUNS"`, which returns the N latest runs of ANY status, and only then filters to conclusion success/failure with jq. So --runs is an upper bound on runs examined, not a target sample size.

The playbook's own worked example shows the gap: playbook/01-assess-first.md Measurement 4 is captioned "N=14 completed runs scanned out of the 40 most recent". Asking for 20 samples can silently yield 6, which directly undermines the tool's own closing advice that a delta must clear the stddev across a meaningful N.

assess-experiment-accuracy.sh shares the same pattern and the same --runs wording, and additionally prints "Runs scanned: <runs_attempted>" where runs_attempted counts only the post-filter run ids.

Fix direction: either make --runs mean what it says (page until N completed runs are collected, with a cap) or correct the documentation and print both numbers prominently ("40 runs listed, 14 completed, 26 skipped as in-progress or cancelled"). Prefer the former, since the flag's purpose is controlling sample size. Apply to both tools consistently.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 --runs N yields N completed runs where the history allows, or reports plainly how many fewer were found and why
- [x] #2 Both tools use identical --runs semantics and wording
- [x] #3 The output distinguishes runs listed from runs actually sampled
- [x] #4 Documentation in the script headers matches the implemented behaviour
<!-- AC:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
--runs N now means N. gh run list has no offset flag, so the shared helper starts at --limit N and doubles the window until N completed runs are collected, the history runs out, or GH_RUNS_MAX_LIST (default 300) is hit. Both tools print an identical scope block distinguishing runs listed, completed and sampled, and when short they name the reason.

Orchestrator verified independently with a limit-honouring stub (30 runs, only 10 completed): --runs 5 previously sampled 1; it now reports 'Runs listed: 20 / Runs completed: 6 / Runs sampled: 5 (--runs 5)' after listing calls at --limit 5, 10 and 20, with exactly 5 run view calls.

assess-experiment-accuracy.sh's misleading 'Runs scanned' (which counted post-filter ids while the header claimed 'last N completed runs') is now 'Runs sampled'. playbook Measurement 4's wording becomes true rather than needing correction, so the playbook was left alone.
<!-- SECTION:FINAL_SUMMARY:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [x] #1 Run /simplify on the changed code and apply the cleanups it surfaces
- [ ] #2 Run /code-review at high effort on the final diff and resolve every finding
<!-- DOD:END -->
