---
id: TASK-34
title: Reconcile README claims that the Measurement 2 tool made false
status: Done
assignee: []
created_date: '2026-08-03 11:20'
updated_date: '2026-08-03 12:25'
labels: []
milestone: M6 - Adoption
dependencies: []
priority: high
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Three claims in README.md became false when tools/assess-dependency-closure.sh landed, and a fourth section now contradicts them. Reported by two different agents.

1. The Quickstart says Measurement 2 has no tool at all. It has one now.
2. The Structure tree lists four tools under tools/. There are five, plus tools/lib/gh-runs.sh.
3. The new 'Security and permissions' section added by TASK-22 says five tools, so README now visibly disagrees with itself in two places.

This is the same class of defect the repo keeps finding in its own documents: a statement that was true when written and was not revisited when the thing it described changed. Fix all sites together and check for others rather than patching the three named here.

While in the file, verify every remaining factual claim against the actual repo contents rather than assuming only these three drifted. Prior passes found a stale tool count, a missing entry in the Structure tree, and a wave count that disagreed with its cited source, so the base rate of drift in this file is high.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 The Quickstart no longer says Measurement 2 has no tool
- [ ] #2 The Structure tree lists all five tools plus tools/lib/
- [ ] #3 No two sections of README state a different tool count
- [ ] #4 Every other factual claim in the README is checked against the repo, and any further drift is fixed or reported
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [ ] #1 Run /simplify on the changed code and apply the cleanups it surfaces
- [ ] #2 Run /code-review at high effort on the final diff and resolve every finding
<!-- DOD:END -->

## Final Summary
Landed in commits 6fc0f5b + 671e678. README Quickstart, Structure tree (five tools + lib), and tool-count self-contradiction all reconciled and rechecked against the repo.
