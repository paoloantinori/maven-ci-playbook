---
id: TASK-24
title: 'Add CONTRIBUTING.md, a root .gitignore, and decide on a CHANGELOG'
status: To Do
assignee: []
created_date: '2026-08-03 07:58'
updated_date: '2026-08-03 08:13'
labels: []
milestone: M5 - Supply chain and repo hygiene
dependencies: []
priority: medium
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
The repository has no CONTRIBUTING.md, no root .gitignore, and no CHANGELOG.md.

CONTRIBUTING matters more here than in a typical repository, because the contribution bar is unusual and currently only implicit. Reading the docs, the standards are visible: measurements over assertions, inference labelled as inference, source conflicts surfaced rather than resolved, published numbers corrected in place where they were published, negative results published with their supporting data. A contributor cannot be expected to infer that from the prose. Write it down, and reference the concrete precedents (the -T0.5C versus -T1C conflict, the 4.5h/week retraction, the preserved wrong prediction in the Quarkus case study) as worked examples of the standard.

The .gitignore gap is small but real: .remember/ is currently untracked only because of a nested .gitignore inside it, which is fragile. A root .gitignore should cover it explicitly along with the usual editor and OS noise, plus any test output directory the M2 harness introduces.

CHANGELOG is optional. The README calls the current state "a v1 extraction", so if versioned releases are intended, start it now while there are three commits to record.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 CONTRIBUTING.md states the evidentiary standard with concrete precedents from the existing documents
- [ ] #2 A root .gitignore covers .remember/, editor and OS noise, and any test output directory
- [ ] #3 A decision on whether to keep a CHANGELOG is recorded, either way
- [ ] #4 Nothing currently tracked becomes ignored by the new .gitignore
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [ ] #1 Run /simplify on the changed code and apply the cleanups it surfaces
- [ ] #2 Run /code-review at high effort on the final diff and resolve every finding
<!-- DOD:END -->
