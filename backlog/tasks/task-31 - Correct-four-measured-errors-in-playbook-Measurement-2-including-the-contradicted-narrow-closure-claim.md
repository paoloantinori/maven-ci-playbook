---
id: TASK-31
title: >-
  Correct four measured errors in playbook Measurement 2, including the
  contradicted narrow-closure claim
status: Done
assignee: []
created_date: '2026-08-03 08:47'
updated_date: '2026-08-03 11:11'
labels: []
milestone: M4 - Evidence breadth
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
- [x] #1 The narrow-closure sentence is replaced by one the measurement supports, with the fraction stated and dated
- [x] #2 case-studies/scalpel-affected-modules.md is checked for the same framing and corrected if it repeats it
- [x] #3 The -Dfull enumeration lists the actual 10 added modules, and explains the non-essential/full dedupe that hid the error
- [x] #4 The hop count and the schema-util count are corrected
- [ ] #5 The CHANGELOG gains a Corrected entry for each figure that moved
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
DoD item 1 vacuous (prose-only diff). DoD item 2 (/code-review) not run; batched for the wave-end documentation review. CHANGELOG entries reported by the agent and held for the commit, per the no-concurrent-CHANGELOG-edits rule.
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
All four errors corrected by re-derivation from live tool runs, nothing transcribed from the task file.

The agent went beyond the brief in the right direction: it re-ran assess-dependency-closure.sh a SECOND time without --profile, because the headline number turns on whether profile activation inflates it. The closure sections came back byte-identical and it printed 41/57 = 71.9% again, so the figure is not an artifact of -Dfull. It also ran the manual check the tool's exit-2 truncation warning prescribes, confirming neither invalid handlebars POM declares an io.apicurio dependency, so nothing of the reactor was hidden.

1. NARROW CLOSURE: REFUTED, not adjusted. 41 of 57 default-reactor modules (71.9%), 41 of 67 under -Dfull (61.2%), only 26 of 67 outside. Arithmetic independently confirmed. The replacement text says plainly that the verdict was right while the sentence justifying it said the opposite of what the graph does, and points at the DISQUALIFIES cell the repo actually lands in.
2. -Dfull ENUMERATION: mechanism verified in the root POM rather than accepted from the report. The non-essential profile is activated by <property><name>!local</name></property> and lists 16 modules including cli, distro and docs; the full profile lists 23, of which those same 16 are duplicates. So -Dfull adds 7 unique <module> entries expanding to 10 reactor modules. Counts 57 and 67 unchanged.
3. schema-resolver is 4 hops, per the tool's HOPS column and the four edges in the document's own printed chain.
4. schema-util is 14, not 13. schema-util/ holds 15 module directories (util-provider plus 14).

A bolded 'Read the build orders, not the profile's <module> list' lesson was added, which is the reusable part: a profile may be activated by the ABSENCE of a property, and several profiles may list the same module, so reading a profile block gives 23 or 7 while the answer is 10. Only diffing two Reactor Build Orders hands it to you.

The case study did repeat the framing and was corrected there too, extending its existing 'Figures corrected' note with a second dated paragraph rather than overwriting it.

ONE CHANGE BEYOND THE FOUR, flagged by the agent and accepted: Measurement 2's 'How:' said 'there is no single script for this in tools/'. That became false when assess-dependency-closure.sh landed, and leaving it would have contradicted the section's own citations of the tool three paragraphs later.

Orchestrator verified: the arithmetic, that the replacement text landed in both files, that the Measurement 3 section is byte-identical to HEAD (another agent owns it concurrently), and that the em-dash CI check passes.
<!-- SECTION:FINAL_SUMMARY:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [x] #1 Run /simplify on the changed code and apply the cleanups it surfaces
- [ ] #2 Run /code-review at high effort on the final diff and resolve every finding
<!-- DOD:END -->
