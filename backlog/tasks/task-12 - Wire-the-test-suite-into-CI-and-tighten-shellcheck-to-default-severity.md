---
id: TASK-12
title: Wire the test suite into CI and tighten shellcheck to default severity
status: Done
assignee: []
created_date: '2026-08-03 07:58'
updated_date: '2026-08-03 11:54'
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
- [x] #1 CI runs the fixture and stub test suite on every push and pull request
- [x] #2 shellcheck runs at default severity with no -S downgrade, and passes
- [x] #3 A .shellcheckrc makes local runs match CI
- [x] #4 The shellcheck glob covers any shared library files as well as tools/*.sh
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
SCOPE ADDED 2026-08-03, now on the critical path: the workflow triggers on push to main and pull_request only, so the pushed feature branch backlog/m1-m2-tooling produced NO CI run at all. Six commits currently have zero CI evidence. TASK-12 must make a push to any branch run the workflow, and must make a deliberate, recorded decision about the duplicate-run behaviour for same-repo pull requests (unfiltered push plus pull_request fires twice for one commit). The decision goes in CONTRIBUTING.md's 'Linting and CI' section alongside the shellcheck no-pin precedent. Sent to the in-flight agent rather than edited underneath it.
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
CI now runs on every branch and runs the suite. VERIFIED AGAINST A REAL RUN, not just locally: run 30811251684 on backlog/m1-m2-tooling, event=push, conclusion=success, both jobs green, matching the agent's stated prediction exactly (one run, event push, both jobs).

Evidence from the runner log rather than from configuration: 'checking 26 files' proves the find-based discovery actually widened (the old glob covered tools/*.sh only); shellcheck ran at 0.9.0, the version ubuntu-latest ships, which is the exact scenario the no-pin decision was made for; the suite executed on the runner under bash 5.2.21, jq-1.7, Python 3.12.3.

Three gaps closed: tools/lib/ and tests/ were unlinted; -S warning was weaker than default. Replaced globbing with find, because a glob cannot report the files it failed to match, which is the same silent under-count failure the tools were just fixed for. The step fails loudly if it discovers nothing.

The '**' filter is load-bearing: '*' does not match a ref containing a slash, so it would still have produced zero runs on a backlog/<x> branch. Same-repo PRs run twice on different commits (branch tip and merge result); accepted rather than deduplicated, with alternatives and reversal condition recorded in CONTRIBUTING.md, closing a cross-reference ci.yml had begun making to text that did not yet exist.

CAVEAT, filed as TASK-36: the runner reports 14 passed / 1 skipped where local reports 15 passed / 0 skipped. test-weight-numeric-locale skips on CI because the runner's awk does not honour a comma-decimal locale. The skip is honest and states its reason, but the guard does not run in CI.
<!-- SECTION:FINAL_SUMMARY:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [x] #1 Run /simplify on the changed code and apply the cleanups it surfaces
- [ ] #2 Run /code-review at high effort on the final diff and resolve every finding
<!-- DOD:END -->
