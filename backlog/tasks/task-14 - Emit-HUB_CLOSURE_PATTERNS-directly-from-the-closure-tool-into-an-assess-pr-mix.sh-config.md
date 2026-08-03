---
id: TASK-14
title: >-
  Emit HUB_CLOSURE_PATTERNS directly from the closure tool into an
  assess-pr-mix.sh config
status: Done
assignee: []
created_date: '2026-08-03 07:58'
updated_date: '2026-08-03 11:22'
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
- [x] #1 The closure tool can emit a ready-to-use HUB_CLOSURE_PATTERNS alternation
- [x] #2 Each emitted pattern carries a provenance comment noting direct or transitive, scope, and hop count
- [x] #3 JAVA_PATTERNS and CI_PATTERNS are emitted as placeholders that assess-pr-mix.sh rejects until filled in from the repo's real path filters
- [x] #4 Regenerating the Apicurio example reproduces the committed pr-mix-config.example.conf closure line
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
DoD item 2 (/code-review) not run. TASK-33 already covers an independent review of assess-dependency-closure.sh; its scope now includes --emit-config and the folding rule.
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
--emit-config FILE added to assess-dependency-closure.sh. Accepts '-' for stdout (moving the report to stderr), and checks writability BEFORE the three Maven runs so a bad path fails immediately rather than after minutes of work. The no-emit report is byte-identical to the pre-change tool.

The folding rule is the substance. A directory collapses to ^dir/ only when EVERY reactor module below it is a closure member; one module outside and the directory splits into its safe children. That produced ^serdes/generic/|^serdes/kafka/|^serdes/pulsar/ rather than a blanket serdes/, and independently produced the same split for utils/ because utils/converter is outside, which nobody had told it. An outside module that is an ANCESTOR of closure members is folded in deliberately (java-sdk's aggregator POM, and the reactor root yielding ^pom\.xml$) with the reason recorded.

All patterns are ^-anchored, and the emitter proves BOTH directions against the reactor module list before writing, refusing on either failure: every member must match, and no non-ancestor outside module may match.

JAVA_PATTERNS and CI_PATTERNS are emitted as deliberately INVALID regexes, so assess-pr-mix.sh rejects the config until a human fills them from the repo's real CI path filters. Proven: the current tool exits 1 with 'not a valid grep -E pattern'. Nothing in a dependency graph says what CI gates its jobs on.
<!-- SECTION:FINAL_SUMMARY:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [x] #1 Run /simplify on the changed code and apply the cleanups it surfaces
- [ ] #2 Run /code-review at high effort on the final diff and resolve every finding
<!-- DOD:END -->
