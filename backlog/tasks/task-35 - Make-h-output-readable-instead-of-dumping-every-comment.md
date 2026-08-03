---
id: TASK-35
title: Make -h output readable instead of dumping every comment
milestone: M6 - Adoption
status: Done
assignee: []
created_date: '2026-08-03 11:20'
labels: []
dependencies: []
priority: low
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
All five tools implement -h as grep '^#' "$0" | sed 's/^#//', which dumps every column-0 comment in the file, including the shebang line and every internal rationale block.

That was tolerable when the headers were short. It is not now: this session added long explanatory comments recording why particular defects were fixed the way they were (the find/pipefail interaction, the rate-limit grep tradeoff, why the jq views are not unified, why DROP_RATE_WARN_PCT is a heuristic). Those comments are valuable and should stay, but they are maintainer rationale, not user help. assess-pr-mix.sh's help output grew from 96 to 131 lines in one task.

The tension is real and worth resolving deliberately rather than by deleting comments: keeping documentation next to the code is good, and a help flag that prints 131 lines is not help.

Options: delimit a help block explicitly (for example everything between the shebang and the first blank comment line, or a sentinel like '#:' for user-facing lines); or move rationale below the argument parser so it is out of the header entirely; or write a short usage function and keep the header for maintainers only. Prefer a mechanism that cannot silently drift, since that is this repo's recurring failure mode: if a maintainer adds a comment in the wrong place the help should not quietly grow.

Apply the same solution to all five tools plus any future one, and note the convention in CONTRIBUTING.md so it is not rediscovered.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 -h prints a focused usage message, not every comment in the file
- [ ] #2 The shebang line no longer appears in help output
- [ ] #3 Maintainer rationale comments are preserved in the source
- [ ] #4 The same mechanism is applied to all five tools and documented in CONTRIBUTING.md
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [ ] #1 Run /simplify on the changed code and apply the cleanups it surfaces
- [ ] #2 Run /code-review at high effort on the final diff and resolve every finding
<!-- DOD:END -->

## Final Summary
All 5 tools use @help/@end sentinels; -h prints only the user-help block (43-74 lines, down from 68-152). All rationale comments stay in place.
