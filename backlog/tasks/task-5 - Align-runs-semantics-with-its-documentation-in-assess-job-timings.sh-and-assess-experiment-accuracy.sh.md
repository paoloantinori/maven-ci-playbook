---
id: TASK-5
title: >-
  Align --runs semantics with its documentation in assess-job-timings.sh and
  assess-experiment-accuracy.sh
milestone: M1 - Trustworthy measurements
status: To Do
assignee: []
created_date: '2026-08-03 07:58'
labels: []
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
- [ ] #1 --runs N yields N completed runs where the history allows, or reports plainly how many fewer were found and why
- [ ] #2 Both tools use identical --runs semantics and wording
- [ ] #3 The output distinguishes runs listed from runs actually sampled
- [ ] #4 Documentation in the script headers matches the implemented behaviour
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [ ] #1 Run /simplify on the changed code and apply the cleanups it surfaces
- [ ] #2 Run /code-review at high effort on the final diff and resolve every finding
<!-- DOD:END -->
