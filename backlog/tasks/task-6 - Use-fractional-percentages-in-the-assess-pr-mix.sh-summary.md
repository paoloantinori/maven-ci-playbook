---
id: TASK-6
title: Use fractional percentages in the assess-pr-mix.sh summary
milestone: M1 - Trustworthy measurements
status: To Do
assignee: []
created_date: '2026-08-03 07:58'
labels: []
dependencies: []
priority: medium
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
assess-pr-mix.sh computes its summary percentages with bash arithmetic, e.g. $(( count_unit * 100 / total )) and $(( count_beneficiary * 100 / total )). Bash integer division truncates: 7 of 40 prints as 17%, not 17.5%, and 1 of 40 prints as 2%.

Its three sibling tools all format fractional values (assess-test-weight.sh via awk "%.1f", assess-job-timings.sh and assess-experiment-accuracy.sh via Python "%.1f"), so this is both a precision loss and an inconsistency across the tool set.

Truncation matters here because BENEFICIARY% is compared against an adoption threshold by a human reading the output, and because playbook/01-assess-first.md quotes the Apicurio figures to one decimal (52.5%, 20.0%, 27.5%) which the tool as written cannot reproduce.

Fix direction: format all three summary percentages with one decimal place via awk, matching assess-test-weight.sh's existing idiom.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 All summary percentages print with one decimal place
- [ ] #2 The tool can reproduce the playbook worked example figures (52.5%, 20.0%, 27.5%) exactly given the same inputs
- [ ] #3 The formatting idiom matches assess-test-weight.sh
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [ ] #1 Run /simplify on the changed code and apply the cleanups it surfaces
- [ ] #2 Run /code-review at high effort on the final diff and resolve every finding
<!-- DOD:END -->
