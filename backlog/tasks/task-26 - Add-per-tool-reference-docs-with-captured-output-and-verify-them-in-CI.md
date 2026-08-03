---
id: TASK-26
title: 'Add per-tool reference docs with captured output, and verify them in CI'
status: Done
assignee: []
created_date: '2026-08-03 07:58'
updated_date: '2026-08-03 08:13'
labels: []
milestone: M6 - Adoption
dependencies:
  - TASK-9
  - TASK-12
priority: medium
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Each tool carries a substantial header comment and implements -h by printing it via `grep '^#' "$0" | sed 's/^#//'`. That works and keeps the docs next to the code, but it has three drawbacks: it also prints the shebang line, it produces a wall of prose with no worked invocation, and nothing verifies that the documented behaviour still matches the implementation. The --runs semantics mismatch filed under M1 is exactly that drift, and it sat in a header comment.

Add a tools/README.md with, per tool, the measurement it implements, a real invocation, real captured output, and the decision the output drives. Capture the output rather than writing it by hand, so it can be regenerated and checked.

Then close the drift loop: have the test suite from M2 assert that the captured example output still matches what the tool produces against the committed fixtures. That turns the documentation into a test, which is the same move the number-consistency check in M4 makes for the prose.

Fix the -h shebang line while in the area.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 tools/README.md documents each tool with a real invocation, captured output, and the decision it drives
- [ ] #2 Example output is generated from the fixtures, not hand-written
- [ ] #3 CI fails when a tool's output no longer matches its documented example
- [ ] #4 -h no longer prints the shebang line
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [ ] #1 Run /simplify on the changed code and apply the cleanups it surfaces
- [ ] #2 Run /code-review at high effort on the final diff and resolve every finding
<!-- DOD:END -->

## Final Summary
Landed. tools/README.md + 6 captured examples under tools/examples/ + docs-tool-examples.sh that regenerates from fixtures and asserts match (drift-catching verified). AC #4 already done by TASK-35.
