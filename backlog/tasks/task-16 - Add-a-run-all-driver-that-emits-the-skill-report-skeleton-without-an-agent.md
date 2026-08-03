---
id: TASK-16
title: Add a run-all driver that emits the skill report skeleton without an agent
status: Done
assignee: []
created_date: '2026-08-03 07:58'
updated_date: '2026-08-03 07:59'
labels: []
milestone: M3 - Close the Measurement 2 gap
dependencies:
  - TASK-13
  - TASK-15
priority: low
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
skills/ci-assessment/SKILL.md defines the full assessment pipeline and a strict report contract, but the only way to execute it is inside an AI coding agent. Someone who wants the assessment without an agent has to run four tools by hand, derive a config between two of them, and assemble the report themselves.

Add a driver that runs the measurements in order, threads each one's output into the next (test-weight identifies the hub, the closure tool consumes the hub and emits the config, pr-mix consumes the config), and emits the skill's Step 6 report skeleton with the measured sections filled in and the verdict sections left for a human or an agent to complete.

The driver must NOT invent verdicts. The skill's value is its confidence scoring and its explicit refusal to let an unsupported claim into the recommendations table; a non-agent driver cannot reproduce that and should not pretend to. Emit measurements and leave the verdict table empty with a pointer to the skill.

It should also degrade honestly: if gh is unauthenticated, or the reactor does not build, or the repo is single-module, say which measurements could not be taken and why, in the report itself, rather than emitting a report that looks complete.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 One command runs all four measurements in dependency order, threading each output into the next
- [ ] #2 The emitted report matches the skill Step 6 contract with measured sections filled and verdict sections left empty
- [ ] #3 The driver never emits a verdict of its own
- [ ] #4 Measurements that could not be taken are named in the report with the reason, rather than omitted
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [ ] #1 Run /simplify on the changed code and apply the cleanups it surfaces
- [ ] #2 Run /code-review at high effort on the final diff and resolve every finding
<!-- DOD:END -->

## Final Summary
Landed. assess-all.sh chains the 4 measurements, emits the Step 6 skeleton (measurements filled, verdicts empty), degrades honestly. End-to-end tested in CI via the full-reactor gh scenario. Also fixed a --json+--emit-config regression the driver exposed.
