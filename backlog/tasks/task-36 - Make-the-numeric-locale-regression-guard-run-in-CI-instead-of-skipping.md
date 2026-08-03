---
id: TASK-36
title: Make the numeric-locale regression guard run in CI instead of skipping
status: In Progress
assignee: []
created_date: '2026-08-03 11:54'
updated_date: '2026-08-03 12:25'
labels: []
milestone: M2 - Test harness
dependencies: []
priority: medium
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
CI run 30811251684 reports 14 passed / 1 skipped, where a local run reports 15 passed / 0 skipped. The skipped case is tests/cases/test-weight-numeric-locale.sh, and it skips with the reason: awk prints '33.3' under LC_ALL=de_DE.utf8 with POSIXLY_CORRECT=1, so that awk does not honour the locale's decimal separator.

The skip is honest and correctly implemented. It states its reason and refuses to pass on a probe that never fired, which is the right behaviour and matches this repo's stance that a skipped job is not a passing one. The problem is the consequence, not the implementation.

WHAT IS UNGUARDED. The case exists because of a real defect found by the TASK-28 review: the hub percentage is formatted by one awk as a string and re-parsed by another for the comparison, so under a comma-decimal locale a module at 33.3% against a 33.2 threshold was silently NOT flagged as a hub, at exit 0, with its own row still reading '33,3%'. The fix pins LC_ALL=C on every awk call. That fix is currently protected by a test that does not run on CI, so a future edit dropping an LC_ALL=C would go green.

GitHub's ubuntu runners ship mawk as /usr/bin/awk, and mawk does not implement POSIX locale-aware decimal formatting, so the defect cannot be reproduced there by setting a locale alone.

Options, roughly in preference order:
1. Install gawk and generate a comma-decimal locale in the CI job, then let the existing case run unchanged. Most faithful, since it exercises the real mechanism, at the cost of an apt step.
2. Restructure the case to inject a stub awk on PATH that emits a comma decimal unconditionally. Runs everywhere with no dependency, but tests a simulation of the mechanism rather than the mechanism.
3. Add a cheap invariant check that every awk invocation in tools/ is LC_ALL=C-pinned. Weaker (it checks the fix's shape, not its effect) but it runs everywhere and catches the realistic regression, which is someone adding an unpinned awk.

Options 1 and 3 together would be defensible: the real mechanism where it can run, and a shape check everywhere. Whatever is chosen, a permanently-skipping case in CI should not be left looking like coverage.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 The locale defect is guarded by something that actually executes in CI
- [ ] #2 If a skip remains, the CI summary makes the permanent skip visible rather than folding it into a green tick
- [ ] #3 The chosen approach is demonstrated to fail against a tree with an unpinned awk
- [ ] #4 tests/README.md records which cases can and cannot run on a stock GitHub runner
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [ ] #1 Run /simplify on the changed code and apply the cleanups it surfaces
- [ ] #2 Run /code-review at high effort on the final diff and resolve every finding
<!-- DOD:END -->
