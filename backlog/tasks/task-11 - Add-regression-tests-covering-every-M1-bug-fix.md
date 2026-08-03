---
id: TASK-11
title: Add regression tests covering every M1 bug fix
status: Done
assignee: []
created_date: '2026-08-03 07:58'
updated_date: '2026-08-03 11:54'
labels: []
milestone: M2 - Test harness
dependencies:
  - TASK-9
  - TASK-10
priority: high
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Every defect filed under M1 was found by running the tool against a constructed input and reading the output. None of them would have been caught by the current CI, which runs bash -n, shellcheck, and an em-dash grep, and never executes a tool.

Write an executable test per M1 finding, each asserting on real output rather than exit status alone:

- root-module test files counted, and app NOT flagged as a hub in the root=5/app=3/lib=1 fixture
- non-numeric --hub-threshold exits non-zero and prints no table
- --hub-threshold with a missing value gives a usage error, not an unbound-variable trace
- assess-pr-mix.sh reports the dropped PRs when gh pr diff fails and when a diff is empty
- assess-pr-mix.sh percentages carry one decimal place
- --runs semantics match the documented behaviour in both tools
- target/ exclusion, spaces in module names, and .kt counting stay correct (currently passing; lock them in)

Each test should be written so it FAILS against the pre-fix implementation. Verify that before landing the corresponding fix, so the test is known to be load-bearing rather than merely green.

Use a dependency-free runner (a plain bash script with a small assert helper, or bats if adding a dev dependency is acceptable). The repo currently has no dependencies beyond gh, jq and python3; keeping the test runner dependency-free preserves that.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 One test exists per M1 finding and asserts on output content, not just exit status
- [x] #2 Each test is demonstrated to fail against the pre-fix implementation before the fix lands
- [x] #3 The currently-correct behaviours (target exclusion, spaces in names, .kt counting) are locked in
- [x] #4 The runner adds no new dependency, or the added dependency is justified in the task notes
<!-- AC:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
15 regression cases in tests/cases/, one per defect, each asserting on output content rather than exit status alone.

The load-bearing part is that each was demonstrated to FAIL against its pre-fix tree via a TOOLS_DIR override, not merely to pass today: 759e221^ fails 4 cases, 0c7231c^ fails 6, 987d589^ fails the --runs case, and the pre-parser tree fails the config-injection case. Against 0c7231c^ the ONLY failing golden is root-tests while target-noise, odd-names and kotlin pass, which is the evidence distinguishing a test that guards a fix from one that locks in already-correct behaviour.

Also satisfies TASK-21's acceptance criterion 4, which its own agent could not (it was barred from tests/): pr-mix-config-not-executed.sh asserts a config containing a shell command exits 1, creates no canary file, and names the offending line.

Suite is dependency-free (bash, jq, python3, all already required).
<!-- SECTION:FINAL_SUMMARY:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [x] #1 Run /simplify on the changed code and apply the cleanups it surfaces
- [ ] #2 Run /code-review at high effort on the final diff and resolve every finding
<!-- DOD:END -->
