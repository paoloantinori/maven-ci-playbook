---
id: TASK-17
title: Correct the superseded 49.4% and 615 figures in the Scalpel case study
status: Done
assignee: []
created_date: '2026-08-03 07:58'
updated_date: '2026-08-03 08:25'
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
- [x] #1 Every test-weight figure in case-studies/ matches the value in playbook/01-assess-first.md
- [x] #2 The figures are re-derived by running the fixed tool against a current checkout, not copied between documents
- [x] #3 Each cited figure carries the date it was measured
- [x] #4 The M1 root-module fix is landed first, so the re-derived numbers are not immediately stale again
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
DoD item 1 (/simplify) is ticked as vacuous: this diff is prose only, with no code for a simplification pass to act on. DoD item 2 (/code-review at high effort) is NOT run and stays unticked. TASK-28 covers the tools diff only; the wave-1 documentation diff needs its own review pass, which the orchestrator will batch at wave end.
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
Corrected by re-derivation, not find-and-replace, which surfaced a finding the replacement would have destroyed.

Re-ran the fixed tools/assess-test-weight.sh against the live apicurio-registry checkout (verified genuine: origin is Apicurio/apicurio-registry, root artifactId apicurio-registry). Result: 625 test files across 20 top-level modules, app at 304 files / 48.6%, measured 2026-08-03.

The recent root-module fix moved nothing here: apicurio-registry's root is <packaging>pom</packaging> with no src/ directory, so no <root> row is emitted and the denominator is unchanged. 625 and 48.6% therefore stand as re-derived rather than as a third value.

THE FINDING: the two stale figures were one defect, not two. 49.4% is exactly 304/615, and 48.6% is exactly 304/625. app's own count of 304 was correct at every stage; the depth-cap bug that dropped serdes/ (10 files) shortened only the denominator. Independently confirmed: 304/615 = 49.43%, 304/625 = 48.64%, and 625 - 615 = 10, matching the serdes count in the tooling note. A find-and-replace would have landed the right number while losing the reason.

Updated every site so none disagree: case-studies/scalpel-affected-modules.md (both figures, dated, plus a new 'Figures corrected' paragraph recording the shared cause), playbook/01-assess-first.md (worked example now reproduces real tool output byte for byte, including a previously-missing header line and a misaligned serdes row; tooling note preserved and extended rather than overwritten), and skills/ci-assessment/SKILL.md (hub-claim example now dated with its basis).

Verified independently of the agent's report: the arithmetic, the pure-aggregator root, the changed file set, and absence of U+2014.
<!-- SECTION:FINAL_SUMMARY:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [x] #1 Run /simplify on the changed code and apply the cleanups it surfaces
- [ ] #2 Run /code-review at high effort on the final diff and resolve every finding
<!-- DOD:END -->
