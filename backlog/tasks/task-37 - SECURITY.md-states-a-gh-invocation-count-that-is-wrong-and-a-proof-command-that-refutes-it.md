---
id: TASK-37
title: >-
  SECURITY.md states a gh-invocation count that is wrong and a proof command
  that refutes it
milestone: M5 - Supply chain and repo hygiene
status: Done
assignee: []
created_date: '2026-08-03 12:46'
labels: []
dependencies: []
priority: high
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Found by the TASK-34 agent, independently confirmed by the orchestrator. Two defects in SECURITY.md, and the second is worse than the first.

1. Line 40 says 'exactly four gh invocations exist'. There are FIVE executable call sites: gh pr diff (assess-pr-mix.sh:293), gh pr list (assess-pr-mix.sh:349), gh run list (lib/gh-runs.sh:126), and gh run view TWICE (lib/gh-runs.sh:194 and :210). There are four DISTINCT COMMANDS, which is what README.md correctly says. So the security-relevant claim (the API surface is four read-only commands) is true, and the number attached to it is wrong.

2. Lines 106-107 offer 'grep -nw gh tools/*.sh tools/lib/*.sh' as the reproduction, commented 'Prints four call sites, all reads'. It prints 45 lines, most of them comments and error strings containing the word gh. VERIFIED: the command returns 45.

The second defect is the serious one. SECURITY.md's entire credibility rests on every claim shipping with a command that reproduces it, and this one ships a command that REFUTES it. A reader who does the responsible thing and runs the check finds 45 lines where four were promised, and now has no reason to trust anything else in the file. That is worse than having offered no command at all.

Fix both. Give a reproduction command that actually isolates executable call sites rather than word matches (an anchored pattern excluding comment lines, or a documented one-liner whose real output is pasted alongside). Then RUN the command you ship and paste its literal output next to the claim, so the two cannot drift apart again. State four distinct commands and five call sites if both numbers are wanted, and make clear which one carries the security meaning.

While in the file, re-run every other reproduction command it offers and confirm each still produces what the surrounding prose says it does. One was wrong; check the rest rather than assuming they are fine.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 The invocation count in SECURITY.md matches reality, and distinguishes distinct commands from call sites
- [ ] #2 Every reproduction command in SECURITY.md is run, and its literal output is what the prose claims
- [ ] #3 The gh call-site command isolates executable calls rather than word matches
- [ ] #4 Any other self-refuting claim found in the file is fixed or reported
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [ ] #1 Run /simplify on the changed code and apply the cleanups it surfaces
- [ ] #2 Run /code-review at high effort on the final diff and resolve every finding
<!-- DOD:END -->

## Final Summary
Landed in SECURITY.md. The gh surface is four distinct read-only subcommands across five call sites; the prose states both and the repro command isolates executable call sites with its literal output pasted beneath.
