---
id: TASK-18
title: Add a CI check for cross-document number consistency
status: Done
assignee: []
created_date: '2026-08-03 07:58'
updated_date: '2026-08-03 12:25'
labels: []
milestone: M4 - Evidence breadth
dependencies:
  - TASK-17
priority: medium
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
The same measured quantity appears in several documents (the hub percentage in playbook/01-assess-first.md, case-studies/scalpel-affected-modules.md and skills/ci-assessment/SKILL.md; the reactor module counts; the noise floor; the compute-cost figures). The 49.4%-versus-48.6% drift shows these fall out of sync silently, and the repository's whole argument rests on its numbers being trustworthy.

Add a mechanical check. The lightest workable form: a manifest listing each shared figure once with its value, source, and measurement date, plus a CI step asserting that every occurrence in the docs matches the manifest. That inverts the problem from "notice the drift" to "update the manifest", and gives a natural place to record measurement dates, which the docs currently carry inconsistently.

Note the em-dash check in ci.yml as precedent: this repository already enforces a prose invariant in CI, so a numeric one is in keeping.

Keep it deliberately dumb. A grep-based check that fails loudly on a mismatch is worth far more than a clever parser that silently misses cases, which is the same argument the tools themselves make about failing loudly rather than coercing.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Shared figures are declared once in a manifest with value, source, and measurement date
- [ ] #2 CI fails when a document states a value that disagrees with the manifest
- [ ] #3 The check would have caught the 49.4% and 615 drift
- [ ] #4 Adding a new shared figure requires only a manifest entry
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [ ] #1 Run /simplify on the changed code and apply the cleanups it surfaces
- [ ] #2 Run /code-review at high effort on the final diff and resolve every finding
<!-- DOD:END -->

## Final Summary
Landed in commit 671e678. shared-figures.conf is the single source of truth and tests/checks/check-shared-figures.sh (a CI lint step) asserts every document agrees; 11 figures, 56 occurrences, 7 documents all agree today.
