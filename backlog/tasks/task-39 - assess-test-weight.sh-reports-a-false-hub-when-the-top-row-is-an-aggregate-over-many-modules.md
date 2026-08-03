---
id: TASK-39
title: >-
  assess-test-weight.sh reports a false hub when the top row is an aggregate
  over many modules
milestone: M1 - Trustworthy measurements
status: To Do
assignee: []
created_date: '2026-08-03 12:53'
labels: []
dependencies: []
priority: high
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Found while measuring nine public reactors for TASK-19. This is a tool defect, not a threshold question, and it produces exactly the failure this repo exists to prevent: a confident, fully formatted, wrong structural verdict.

The tool counts test files recursively under each top-level directory. When that directory is an aggregator spanning many modules, its row is a SUM, not a module, and the hub verdict then describes something that does not exist.

Measured cases:
  Camel     components/  68.4%  spanning 495 POMs
  Quarkus   extensions/  57.2%  spanning 921 POMs
  Keycloak  testsuite/   37.8%  spanning 32 POMs

Both Camel and Quarkus are flagged as hub-dominated. Drilling into Camel's components, the largest direct child is camel-spring-parent at 968 files, 7.4% of the 13150 reactor total (an agent separately reported 10.8% for the largest member; that figure did not reproduce on a direct-children scan and should be re-derived rather than cited). Either way, nothing inside approaches 68.4%. NEITHER REACTOR HAS A HUB in Measurement 1's sense.

Why it matters: the hub verdict is the first input to the decision table and drives DISQUALIFIED verdicts in the assessment skill. A false hub tells a project that module-level test skipping has a low ceiling when it may have a high one, which is the expensive direction of the error. Quarkus is the paradigm case where affected-module detection genuinely pays, and this tool would tell a Quarkus maintainer not to bother.

Note the mechanism precisely before fixing. Camel's components/ HAS its own pom.xml, so the rollup happens through the tool's pom.xml branch (which counts recursively), not through its pure-category branch. Both branches can produce this, and a fix that only handles category directories will miss the aggregator case.

Direction: when a flagged row aggregates more than one module, say so and report the largest single member alongside the aggregate, so a reader can tell 'one module holds half the tests' from 'a directory of 495 modules holds half the tests between them'. Those are opposite structural situations and the decision table treats them identically today. Consider whether the verdict should be suppressed, qualified, or recomputed against single modules; make that a stated decision rather than an implementation detail.

TASK-19 added a caveat to Measurement 1's prose. The tool itself still reports the false verdict, and prose does not travel with the output.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 A flagged row that aggregates several modules is identified as an aggregate in the output
- [ ] #2 The largest single member is reported alongside the aggregate share
- [ ] #3 The decision about whether an aggregate can be a hub is stated explicitly in the playbook
- [ ] #4 Camel and Quarkus no longer produce an unqualified hub verdict, verified against real checkouts
- [ ] #5 Regression fixtures cover both the aggregator-with-pom and the pure-category shapes
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [ ] #1 Run /simplify on the changed code and apply the cleanups it surfaces
- [ ] #2 Run /code-review at high effort on the final diff and resolve every finding
<!-- DOD:END -->
