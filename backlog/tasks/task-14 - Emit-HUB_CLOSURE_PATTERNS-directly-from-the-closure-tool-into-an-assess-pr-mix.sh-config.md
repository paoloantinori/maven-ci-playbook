---
id: TASK-14
title: >-
  Emit HUB_CLOSURE_PATTERNS directly from the closure tool into an
  assess-pr-mix.sh config
status: To Do
assignee: []
created_date: '2026-08-03 07:58'
updated_date: '2026-08-03 07:59'
labels: []
milestone: M3 - Close the Measurement 2 gap
dependencies:
  - TASK-13
priority: high
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Once assess-dependency-closure.sh exists, the remaining manual step between Measurement 2 and Measurement 3 is transcribing the closure into an assess-pr-mix.sh config as a grep -E alternation. tools/pr-mix-config.example.conf shows how error-prone that is: its comments have to explain that schema-util is included via one direct edge, that schema-resolver is transitive-only at test scope three hops down, and that schema-validation was dropped on re-derivation after an earlier draft wrongly included it.

Add a mode that emits HUB_CLOSURE_PATTERNS directly from the computed closure, so the config is generated rather than hand-transcribed. Generate the whole config skeleton where possible: JAVA_PATTERNS and CI_PATTERNS still have to come from the target repo's real path-filter block (the skill is emphatic that inventing them measures nothing), so those should be emitted as clearly marked placeholders that the tool refuses to treat as valid input.

Preserve the provenance the example config demonstrates: emit a comment per pattern recording whether the module is direct or transitive, at what scope, and how many hops down.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 The closure tool can emit a ready-to-use HUB_CLOSURE_PATTERNS alternation
- [ ] #2 Each emitted pattern carries a provenance comment noting direct or transitive, scope, and hop count
- [ ] #3 JAVA_PATTERNS and CI_PATTERNS are emitted as placeholders that assess-pr-mix.sh rejects until filled in from the repo's real path filters
- [ ] #4 Regenerating the Apicurio example reproduces the committed pr-mix-config.example.conf closure line
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [ ] #1 Run /simplify on the changed code and apply the cleanups it surfaces
- [ ] #2 Run /code-review at high effort on the final diff and resolve every finding
<!-- DOD:END -->
