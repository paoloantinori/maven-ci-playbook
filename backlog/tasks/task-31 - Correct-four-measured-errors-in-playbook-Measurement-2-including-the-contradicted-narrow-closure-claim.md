---
id: TASK-31
title: >-
  Correct four measured errors in playbook Measurement 2, including the
  contradicted narrow-closure claim
milestone: M4 - Evidence breadth
status: To Do
assignee: []
created_date: '2026-08-03 08:47'
labels: []
dependencies: []
priority: high
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
tools/assess-dependency-closure.sh (TASK-13) measured playbook/01-assess-first.md's Measurement 2 against the live apicurio-registry checkout and found four errors. Three were independently re-confirmed by the orchestrator. Correct all four in place, per playbook/03-experiments.md's own standard.

1. THE ONE THAT MATTERS. Measurement 2's closing paragraph says 'the closure is still narrow relative to the reactor'. Measured, the closure is 41 of 57 default-reactor modules, 71.9% (61.2% of the 67-module -Dfull reactor). The decision table in the same document puts 'Hub's closure covers most of the reactor' in the DISQUALIFIES column, so the direction of the Scalpel conclusion survives, but the stated reason is the opposite of what the numbers say. This is the sentence a reader takes away. Rewrite it to match the measurement, and check whether case-studies/scalpel-affected-modules.md repeats the same framing.

2. The -Dfull enumeration is stale. It says -Dfull activates 'cli, distro and its two sub-modules, docs and its two sub-modules, go-sdk, mcp, and the operator family'. CONFIRMED WRONG: cli, distro (+2) and docs (+2) are in the DEFAULT reactor. They live in a 'non-essential' profile activated by the absence of -Dlocal, and they also appear in the 'full' profile's module list, which Maven dedupes. That is precisely how the enumeration could look correct while being wrong, and it is worth stating, because it is a reusable lesson about reading profile-activated module lists. The real 10 additions are go-sdk, mcp, the 4 operator modules, console-plugin/backend, and utils/{exportConfluent,extra-tests,flink}. The 57 and 67 counts are correct and stay.

3. schema-resolver is 4 hops from the hub, not 3. The document's own printed chain (app -> avro-serde-kafka -> serde-kafka-common -> serde-common -> schema-resolver) has 4 edges. Fix the numeral, keep the chain.

4. 'schema-util-provider ... itself pulls in the other 13 schema-util-* artifacts' is 14. CONFIRMED: the document's own parenthetical on the next line enumerates 14 names.

Re-derive rather than transcribing these numbers, and date every figure. Extend the existing correction record instead of overwriting it; this repo keeps the history of a correction.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 The narrow-closure sentence is replaced by one the measurement supports, with the fraction stated and dated
- [ ] #2 case-studies/scalpel-affected-modules.md is checked for the same framing and corrected if it repeats it
- [ ] #3 The -Dfull enumeration lists the actual 10 added modules, and explains the non-essential/full dedupe that hid the error
- [ ] #4 The hop count and the schema-util count are corrected
- [ ] #5 The CHANGELOG gains a Corrected entry for each figure that moved
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [ ] #1 Run /simplify on the changed code and apply the cleanups it surfaces
- [ ] #2 Run /code-review at high effort on the final diff and resolve every finding
<!-- DOD:END -->
