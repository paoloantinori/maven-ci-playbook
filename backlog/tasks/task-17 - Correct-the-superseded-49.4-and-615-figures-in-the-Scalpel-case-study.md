---
id: TASK-17
title: Correct the superseded 49.4% and 615 figures in the Scalpel case study
status: To Do
assignee: []
created_date: '2026-08-03 07:58'
updated_date: '2026-08-03 07:59'
labels: []
milestone: M4 - Evidence breadth
dependencies:
  - TASK-2
priority: high
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
case-studies/scalpel-affected-modules.md carries two figures that the playbook itself has already superseded, and attributes one of them to the document that corrects it.

Line 100: "(`app` holds 49.4% of the reactor's test files, per `playbook/01-assess-first.md` Measurement 1)". playbook/01-assess-first.md reports 48.6%, in the table at line 42 and again in the hub verdict at line 50.

Line 156: "negligible against the reactor's 615 test files". playbook/01-assess-first.md line 60 explicitly identifies 615 files across 19 modules as the pre-bugfix number produced by the depth-cap and pipefail defects, superseded by 625 across 20 modules. skills/ci-assessment/SKILL.md line 239 already uses the corrected 48.6%.

So the case study cites the corrected document while quoting the numbers that document retracts. This matters more here than it would elsewhere: playbook/03-experiments.md's "When your own published number fails the audit" section is built on the argument that a number matching its source is not thereby verified, and that a refuted figure must be corrected where it was published rather than left standing. Leaving stale numbers in the case study contradicts the repository's own stated standard in the same repository.

Re-derive rather than find-and-replace. The corrected 48.6% and 625 both predate the M1 root-module fix, so they may move again once assess-test-weight.sh counts correctly. Re-run the fixed tool against a current apicurio-registry checkout, record the measurement date, and update all sites together.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Every test-weight figure in case-studies/ matches the value in playbook/01-assess-first.md
- [ ] #2 The figures are re-derived by running the fixed tool against a current checkout, not copied between documents
- [ ] #3 Each cited figure carries the date it was measured
- [ ] #4 The M1 root-module fix is landed first, so the re-derived numbers are not immediately stale again
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [ ] #1 Run /simplify on the changed code and apply the cleanups it surfaces
- [ ] #2 Run /code-review at high effort on the final diff and resolve every finding
<!-- DOD:END -->
