---
id: TASK-22
title: Add SECURITY.md and a read-only permissions statement
status: To Do
assignee: []
created_date: '2026-08-03 07:58'
updated_date: '2026-08-03 08:12'
labels: []
milestone: M5 - Supply chain and repo hygiene
dependencies:
  - TASK-21
priority: high
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
This repository asks readers to run shell scripts against their own repositories using their authenticated gh credentials, and provides no security documentation at all. There is no SECURITY.md, no statement of what the tools access, and no statement of what they do not do.

The reassuring facts are all true and all currently unstated: the tools only read (no gh command in any of them mutates anything, and assess-experiment-accuracy.sh's header already says "No new CI compute: reads existing GitHub Actions run history only"); they need only read scope on the target repository; they write nothing outside mktemp files that are removed on exit; and they send nothing anywhere.

Add:
- SECURITY.md with a vulnerability reporting channel
- a short section in README.md stating exactly what the tools read, what gh scopes they need, that they never write, and that assess-pr-mix.sh's config file is user-supplied input (cross-referencing the parser task)
- a note that these are assessment tools intended to be run by a human against a repository they already have access to, not CI-gating checks that should be handed untrusted input
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 SECURITY.md exists with a reporting channel
- [ ] #2 README states what the tools read, which gh scopes they need, and that they never write
- [ ] #3 The statement is verified against the actual gh invocations in all four tools rather than asserted
- [ ] #4 The intended threat model (human-run assessment, not untrusted-input CI gate) is stated
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [ ] #1 Run /simplify on the changed code and apply the cleanups it surfaces
- [ ] #2 Run /code-review at high effort on the final diff and resolve every finding
<!-- DOD:END -->
