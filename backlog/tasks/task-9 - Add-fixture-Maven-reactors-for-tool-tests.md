---
id: TASK-9
title: Add fixture Maven reactors for tool tests
milestone: M2 - Test harness
status: To Do
assignee: []
created_date: '2026-08-03 07:58'
labels: []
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
- [ ] #1 tests/fixtures/ contains the layouts listed in the description, each with a README stating its expected counts
- [ ] #2 Fixtures are committed files, not generated at test time
- [ ] #3 Every fixture is small enough to inspect by hand
- [ ] #4 The expected output for each fixture is recorded alongside it
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [ ] #1 Run /simplify on the changed code and apply the cleanups it surfaces
- [ ] #2 Run /code-review at high effort on the final diff and resolve every finding
<!-- DOD:END -->
