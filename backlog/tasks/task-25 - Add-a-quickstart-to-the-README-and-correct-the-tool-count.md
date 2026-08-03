---
id: TASK-25
title: Add a quickstart to the README and correct the tool count
status: Done
assignee: []
created_date: '2026-08-03 07:58'
updated_date: '2026-08-03 08:27'
labels: []
milestone: M6 - Adoption
dependencies: []
priority: high
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
README.md's "How to use this" section is a five-step reading list beginning "Start with playbook/01-assess-first.md" and "Run the three tools in tools/ against your own repo before reading any further". A reader who wants to do that has to open a 2400-word document, work out which tool maps to which measurement, discover that Measurement 2 has no tool, and hand-build a config file for Measurement 3 before the third tool will run at all.

Add a quickstart that gets a reader from clone to a first real number quickly, ideally under five minutes:

- prerequisites, with a version check (gh authenticated, jq, python3, bash 4+ for the associative-array and [[ ]] constructs used)
- the single command that produces the most informative first result, which is assess-test-weight.sh, since it needs no credentials, no config, and no network, and it produces the hub verdict that gates everything else
- how to read that output in two sentences
- what to do next depending on whether a hub was found

The README also currently says "the three tools in tools/" while tools/ holds four (assess-experiment-accuracy.sh was added in the most recent commit but the README count was not updated). Fix that in passing.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 A reader can get from clone to a first real measurement in under five minutes following only the quickstart
- [x] #2 Prerequisites are stated with a way to verify each one
- [x] #3 The first command needs no credentials, no config file, and no network
- [x] #4 The README no longer says three tools when there are four
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
DoD item 1 (/simplify) ticked as vacuous: prose-only diff, no code to simplify. DoD item 2 (/code-review) NOT run, stays unticked; batched for a wave-end documentation review.
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
Added a quickstart placed after 'The thesis'. Prerequisites are per-tool rather than blanket (only assess-test-weight.sh is needed for the first command, and it requires nothing but bash), each with a verification command. First command is assess-test-weight.sh: no credentials, no config, no network. Then how to read the output in two sentences, then a next step branching on whether a hub was found.

All sample output was generated fresh against the live apicurio-registry checkout and re-verified after a concurrent edit to the tool landed mid-task. No-hub and <root>-row behaviour were each confirmed on purpose-built scratch reactors, since the reference repo exhibits neither.

TWO FINDINGS BEYOND SCOPE, both independently verified by the orchestrator:

1. README's Origin section claimed '59m55s down to 43m59s across four waves of optimizations'. Discussion #8364 actually documents THREE waves across four baselines (v1 pre-optimization, then Post First/Second/Third Wave as v2/v3/v4), and labels both figures 'Total shard time', not wall clock. Confirmed by fetching the discussion directly: it contains 'Post First Wave', 'Post Second Wave', 'Post Third Wave' and the line 'Cumulative improvement from v1: 59m55s -> 43m59s'. Corrected in README to 'total shard time ... across three waves'.

2. tools/assess-job-timings.sh and tools/assess-experiment-accuracy.sh both declare 'Requires: gh, jq, python3', but neither invokes a jq binary. Every use is 'gh --jq', which is gh's embedded gojq. Confirmed: no non---jq jq invocation exists in any tool. Not fixed here (those two files are being edited concurrently); handed to the agent that owns them.

Also fixed: the Structure tree was missing assess-experiment-accuracy.sh and .github/workflows/ci.yml; step 3 now gives the fourth tool a place in the reading order; the 'three tools' count was replaced with 'the assessment tools' rather than a bare four, since three are assessment tools and the fourth belongs to the experiment stage.

Cleanup: the agent left a ~/src/apicurio-registry symlink used to produce a realistic path in the sample output. Removed.
<!-- SECTION:FINAL_SUMMARY:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [x] #1 Run /simplify on the changed code and apply the cleanups it surfaces
- [ ] #2 Run /code-review at high effort on the final diff and resolve every finding
<!-- DOD:END -->
