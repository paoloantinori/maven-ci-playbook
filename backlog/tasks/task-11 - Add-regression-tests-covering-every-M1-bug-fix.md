---
id: TASK-11
title: Add regression tests covering every M1 bug fix
status: In Progress
assignee: []
created_date: '2026-08-03 07:58'
updated_date: '2026-08-03 11:00'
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
- [ ] #1 One test exists per M1 finding and asserts on output content, not just exit status
- [ ] #2 Each test is demonstrated to fail against the pre-fix implementation before the fix lands
- [ ] #3 The currently-correct behaviours (target exclusion, spaces in names, .kt counting) are locked in
- [ ] #4 The runner adds no new dependency, or the added dependency is justified in the task notes
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [ ] #1 Run /simplify on the changed code and apply the cleanups it surfaces
- [ ] #2 Run /code-review at high effort on the final diff and resolve every finding
<!-- DOD:END -->
