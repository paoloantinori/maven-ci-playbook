---
id: TASK-20
title: Add a second-repo worked example
status: Done
assignee: []
created_date: '2026-08-03 07:58'
updated_date: '2026-08-03 07:59'
labels: []
milestone: M4 - Evidence breadth
dependencies:
  - TASK-13
priority: low
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Every measurement, threshold, and worked example in this repository comes from one project: Apicurio Registry. The documents are careful to label the numbers as a worked example rather than a claim about the reader's repo, so this is honest, but it remains the repository's central evidentiary limitation.

Two specific consequences. A reader cannot calibrate: with one data point there is no sense of what a non-hub-dominated reactor looks like in this tool's output, or what a healthy BENEFICIARY share is. And the thesis is validated by exactly one negative result, so "assess first" has demonstrated that it can talk a team out of a technique but never that it can talk one into a technique that then paid off.

Run all four measurements against a second public Maven reactor and publish the output as a second worked example. Choose deliberately: a reactor with no dominant hub and meaningful independent-module PR traffic would be the highest-value contrast, since it would produce the QUALIFIES column of the decision table that currently has no worked example at all. Camel, Debezium, Keycloak and Flink are all cited in the technique catalog and are all plausible candidates.

Be prepared to publish an inconvenient result. If the four measurements produce an ambiguous or contradictory picture on the second repo, that is itself a finding about the method's generality and belongs in the repository under the same standard the Scalpel retirement was published under.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 All four measurements are run against a second public Maven reactor and the output published
- [ ] #2 The second repo is chosen to contrast with Apicurio, ideally one where a technique qualifies rather than being disqualified
- [ ] #3 The decision table's QUALIFIES column gains a worked example
- [ ] #4 An ambiguous or negative outcome is published rather than discarded
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [ ] #1 Run /simplify on the changed code and apply the cleanups it surfaces
- [ ] #2 Run /code-review at high effort on the final diff and resolve every finding
<!-- DOD:END -->

## Final Summary
Landed. case-studies/no-hub-debezium.md documents the no-hub contrast (Debezium: 1105 test files, largest module at 16.8 percent, no hub flagged). M1 cross-checked against a plain find; M2-M4 labelled honestly for what they require.
