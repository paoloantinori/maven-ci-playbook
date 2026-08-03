---
id: TASK-12
title: Wire the test suite into CI and tighten shellcheck to default severity
status: In Progress
assignee: []
created_date: '2026-08-03 07:58'
updated_date: '2026-08-03 11:10'
labels: []
milestone: M2 - Test harness
dependencies:
  - TASK-11
priority: high
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
.github/workflows/ci.yml currently runs `bash -n`, `shellcheck -S warning tools/*.sh`, and a grep for U+2014. It never executes a tool, so the test suite from the sibling tasks would not run in CI unless it is wired in.

Two changes:

1. Add a test job that runs the fixture and stub-driven suite. It needs no credentials, so it can run on every PR.
2. Tighten shellcheck. CI pins -S warning, which suppresses info and style findings. The four scripts are already clean at shellcheck's DEFAULT severity (verified during the assessment), so dropping -S warning costs nothing today and prevents regression. Consider also adding a .shellcheckrc so local runs match CI exactly.

Optionally extend linting to cover what is currently unchecked: the skill file and the example config are never linted, and `shellcheck tools/*.sh` does not cover any shared library added under tools/lib/ unless the glob is widened.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 CI runs the fixture and stub test suite on every push and pull request
- [ ] #2 shellcheck runs at default severity with no -S downgrade, and passes
- [ ] #3 A .shellcheckrc makes local runs match CI
- [ ] #4 The shellcheck glob covers any shared library files as well as tools/*.sh
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
SCOPE ADDED 2026-08-03, now on the critical path: the workflow triggers on push to main and pull_request only, so the pushed feature branch backlog/m1-m2-tooling produced NO CI run at all. Six commits currently have zero CI evidence. TASK-12 must make a push to any branch run the workflow, and must make a deliberate, recorded decision about the duplicate-run behaviour for same-repo pull requests (unfiltered push plus pull_request fires twice for one commit). The decision goes in CONTRIBUTING.md's 'Linting and CI' section alongside the shellcheck no-pin precedent. Sent to the in-flight agent rather than edited underneath it.
<!-- SECTION:NOTES:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [ ] #1 Run /simplify on the changed code and apply the cleanups it surfaces
- [ ] #2 Run /code-review at high effort on the final diff and resolve every finding
<!-- DOD:END -->
