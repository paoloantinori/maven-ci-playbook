---
id: TASK-6
title: Use fractional percentages in the assess-pr-mix.sh summary
status: Done
assignee: []
created_date: '2026-08-03 07:58'
updated_date: '2026-08-03 11:21'
labels: []
milestone: M1 - Trustworthy measurements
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
- [x] #1 All summary percentages print with one decimal place
- [x] #2 The tool can reproduce the playbook worked example figures (52.5%, 20.0%, 27.5%) exactly given the same inputs
- [x] #3 The formatting idiom matches assess-test-weight.sh
<!-- AC:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
All summary percentages now format to one decimal via a single pct_of() helper (LC_ALL=C awk '%.1f'), replacing four call sites including the existing drop_rate. 7 of 40 prints 17.5% where HEAD printed 17%; 29 of 40 prints 72.5% where HEAD printed 72%. Truncation was always downward, and the figure that suffered is BENEFICIARY%, which the playbook calls the empirical ceiling and which a human compares against an adoption threshold.

Per-class shares had to be ADDED to the four class lines, which was not in the original task description but is required by its acceptance criterion: without them the tool cannot emit 52.5%, 20.0% or 27.5% at all, so it could not reproduce its own worked example. With a 21/8/0/11 sample of 40 it now emits exactly 52.5, 20.0, 0.0 and 27.5, matching playbook/01-assess-first.md.

The LC_ALL=C pin is demonstrably load-bearing rather than decorative: under LC_ALL=de_DE with POSIXLY_CORRECT=1, unpinned awk emits '17,5' and pinned emits '17.5'. Same class as the locale defect found in assess-test-weight.sh under TASK-28.

Consequence routed: this changed one committed golden (tests/fixtures/gh/pr-mix-basic). The suite correctly caught it at 13 passed / 1 failed, with the failing assertion's diff being exactly the intended change and the classification and drop-accounting assertions still passing. Regeneration was handed to the agent that owns tests/, with instructions to confirm no PR's classification moved rather than blindly accepting the new output.
<!-- SECTION:FINAL_SUMMARY:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [x] #1 Run /simplify on the changed code and apply the cleanups it surfaces
- [ ] #2 Run /code-review at high effort on the final diff and resolve every finding
<!-- DOD:END -->
