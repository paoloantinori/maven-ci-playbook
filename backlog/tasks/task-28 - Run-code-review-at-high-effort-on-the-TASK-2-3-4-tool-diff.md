---
id: TASK-28
title: Run /code-review at high effort on the TASK-2/3/4 tool diff
milestone: M1 - Trustworthy measurements
status: To Do
assignee: []
created_date: '2026-08-03 08:12'
labels: []
dependencies: []
priority: high
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
TASK-2, TASK-3 and TASK-4 are functionally complete and verified (17/17 checks pass, shellcheck clean at default severity), but their shared definition-of-done item #2 is unmet: the review was a manual read-through by the implementing session rather than /code-review dispatched at high effort, because that session could not dispatch subagents. The box has been unticked on all three rather than left falsely green.

The three tasks share one diff across two files, so one review covers all of them:
  tools/assess-test-weight.sh  (<root> row and denominator fix; --hub-threshold validation; require_value)
  tools/assess-pr-mix.sh       (fetch_pr_files with rate-limit retry; listed/classified/dropped reporting; drop-rate warning; --limit validation)

Review the diff of those two files against their state at commit c4fdedd. Areas the manual pass flagged as worth a second, independent look:
  - the find/pipefail interaction guarded by [[ -d $REPO_ROOT/src/test ]], which is the class of bug that already bit this tool once
  - whether <root> participating in hub detection is the right call, and whether the label can collide with a real module
  - the rate-limit detection regex in fetch_pr_files, which pattern-matches gh stderr text and will silently stop retrying if gh rewords its messages
  - the shared errfile plus trap, and whether fetch_pr_files returning 0 with empty output is correctly distinguished from failure
  - the 10% DROP_RATE_WARN_PCT threshold, which is chosen, not derived
  - regex correctness of ^([0-9]+|[0-9]*\.[0-9]+)$ for the threshold

Resolve every finding. If a finding invalidates a claim in TASK-2, TASK-3 or TASK-4's final summary, correct that summary too rather than leaving the wrong account standing, per the standard playbook/03-experiments.md sets for this repository's own published numbers. On completion, tick DoD item #2 on all three tasks.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 The diff of tools/assess-test-weight.sh and tools/assess-pr-mix.sh against c4fdedd is reviewed at high effort by an independent reviewer, not the implementing session
- [ ] #2 Every finding is resolved or explicitly recorded as accepted with a reason
- [ ] #3 Any final summary on TASK-2, TASK-3 or TASK-4 invalidated by a finding is corrected
- [ ] #4 DoD item 2 is ticked on TASK-2, TASK-3 and TASK-4
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [ ] #1 Run /simplify on the changed code and apply the cleanups it surfaces
- [ ] #2 Run /code-review at high effort on the final diff and resolve every finding
<!-- DOD:END -->
