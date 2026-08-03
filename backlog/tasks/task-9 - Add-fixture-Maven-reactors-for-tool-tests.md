---
id: TASK-9
title: Add fixture Maven reactors for tool tests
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
There is no way to exercise assess-test-weight.sh without pointing it at a real Maven repository, which makes every behavioural claim about it unverifiable in CI and is the direct reason two silent-wrong-answer bugs (root-module exclusion, unvalidated --hub-threshold) shipped.

Build a small set of synthetic reactors under tests/fixtures/, each a few empty files plus stub pom.xml files, covering the layouts the tool claims to handle and the ones that broke it:

- flat: root aggregator, several sibling modules with their own pom.xml
- root-tests: root module with its own src/test/** (the case currently dropped)
- nested-category: a pure category directory whose modules sit two levels deep, e.g. serdes/kafka/avro-serde/pom.xml (the depth-cap bug documented in playbook/01-assess-first.md's tooling note)
- target-noise: generated sources under target/ that must be excluded
- odd-names: directory names containing spaces (verified working today, worth locking in)
- kotlin: .kt test sources alongside .java
- empty: a reactor with no test files at all, which must exit non-zero with the documented message

Fixtures should be committed files rather than generated at test time, so a failure is inspectable. Keep them tiny: empty .java files are sufficient, the tool only counts.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 tests/fixtures/ contains the layouts listed in the description, each with a README stating its expected counts
- [x] #2 Fixtures are committed files, not generated at test time
- [x] #3 Every fixture is small enough to inspect by hand
- [x] #4 The expected output for each fixture is recorded alongside it
<!-- AC:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
Seven Maven fixture reactors under tests/fixtures/maven/, each with a README stating expected counts and an expected.txt golden (absolute path replaced by @FIXTURE@): flat, root-tests, nested-category, target-noise, odd-names, kotlin, empty. All committed files, none generated at test time. Counts are deliberately distinct per fixture so no row order depends on sort's last-resort comparison.

All seven verified byte-identical to their goldens. Orchestrator independently re-ran root-tests and nested-category: both PASS.

The agent did not stop at green. It ran counterfactuals to prove the guards actually bite: with the category-detection fix reverted, serdes vanishes and app reads 100%; with the src skip removed, root-tests reports total 9 with a bogus src row and NO hub verdict at all. That second counterfactual is an independent reproduction of the double-count regression the TASK-28 reviewer found separately, from a different direction. Two agents, two methods, same defect.

DoD item 2 satisfied: the harness was reviewed by the concurrent TASK-28 review pass in the same checkout, and independently verified here.
<!-- SECTION:FINAL_SUMMARY:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [x] #1 Run /simplify on the changed code and apply the cleanups it surfaces
- [x] #2 Run /code-review at high effort on the final diff and resolve every finding
<!-- DOD:END -->
