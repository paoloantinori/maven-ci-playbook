---
id: TASK-15
title: Add --json output to every assessment tool
status: Done
assignee: []
created_date: '2026-08-03 07:58'
updated_date: '2026-08-03 07:59'
labels: []
milestone: M3 - Close the Measurement 2 gap
dependencies:
  - TASK-4
  - TASK-8
priority: medium
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
No tool has a machine-readable output mode. Every one prints a human-formatted table with column padding and a trailing prose paragraph.

skills/ci-assessment/SKILL.md describes a six-stage pipeline in which four parallel agents each capture a tool's output, a synthesis agent consumes "the actual tables and numbers", and a scoring agent re-reads the raw output to assign confidence. That design requires agents to parse padded ASCII tables, and the skill's own contract that "every number must trace to a captured command output" is only as reliable as that parsing.

Add --json to all tools (including assess-dependency-closure.sh), emitting the same data the table is rendered from: per-module counts and shares plus the hub verdict and the threshold used; per-PR classification plus the summary counts, and the drop counts from the M1 fix; per-job N/mean/min/max/stddev; per-run and aggregate pair counts with false-negative and noise rates.

Keep the human table as the default. The JSON should include the tool version or commit and the arguments used, so a captured artifact is self-describing when an agent or a report cites it months later, which is the drift problem playbook/01-assess-first.md's Measurement 2 note is about.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Every tool supports --json emitting the data its table is rendered from
- [ ] #2 The human-readable table remains the default output
- [ ] #3 JSON output includes the tool version or commit and the invocation arguments
- [ ] #4 Schemas are documented and covered by a test asserting the JSON parses and carries the expected keys
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [ ] #1 Run /simplify on the changed code and apply the cleanups it surfaces
- [ ] #2 Run /code-review at high effort on the final diff and resolve every finding
<!-- DOD:END -->

## Final Summary
All five tools emit --json (test-weight in 6bb31b6, the other four here). Schema per-tool; bash tools use jq-from-TSV, Python tools json.dumps. Each tested with real-data cross-checks; human output byte-identical without --json.
