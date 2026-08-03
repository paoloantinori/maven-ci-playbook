---
id: TASK-25
title: Add a quickstart to the README and correct the tool count
status: To Do
assignee: []
created_date: '2026-08-03 07:58'
updated_date: '2026-08-03 08:12'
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
- [ ] #1 A reader can get from clone to a first real measurement in under five minutes following only the quickstart
- [ ] #2 Prerequisites are stated with a way to verify each one
- [ ] #3 The first command needs no credentials, no config file, and no network
- [ ] #4 The README no longer says three tools when there are four
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [ ] #1 Run /simplify on the changed code and apply the cleanups it surfaces
- [ ] #2 Run /code-review at high effort on the final diff and resolve every finding
<!-- DOD:END -->
