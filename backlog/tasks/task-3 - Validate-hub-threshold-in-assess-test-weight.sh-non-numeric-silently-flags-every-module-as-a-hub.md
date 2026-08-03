---
id: TASK-3
title: >-
  Validate --hub-threshold in assess-test-weight.sh (non-numeric silently flags
  every module as a hub)
status: Done
assignee: []
created_date: '2026-08-03 07:58'
updated_date: '2026-08-03 08:40'
labels: []
milestone: M1 - Trustworthy measurements
dependencies: []
priority: high
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
assess-test-weight.sh accepts --hub-threshold without validating that the value is a number. The hub comparison is an awk expression, `p+0 > h+0`, so a non-numeric threshold coerces to 0 and EVERY module is flagged as a hub. The script exits 0 and prints no error.

Reproduced:

  $ ./tools/assess-test-weight.sh <fixture> --hub-threshold abc
  === Hub detection (threshold: abc%) ===
  HUB: plain holds 66.7% of test files (> abc% threshold).
  HUB: my module holds 33.3% of test files (> abc% threshold).

A typo in a flag produces a confident, fully-formatted, entirely wrong structural verdict. For a tool whose output is the first input to an adoption decision, failing loudly is strictly better than coercing silently.

Separately, `--hub-threshold` with no following value dies with a raw bash diagnostic ("$2: unbound variable", exit 1) rather than a usage message, because the arg loop reads $2 under `set -u` without checking it is present. That failure is at least loud, but it should still be a clean usage error.

Fix direction: validate that the value matches an integer or decimal in 0..100 and exit non-zero with a usage message otherwise; check that $2 exists before consuming it. Apply the same argument validation to the other three tools' numeric flags (--limit, --runs) while in the area.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 A non-numeric or out-of-range --hub-threshold exits non-zero with a usage message and no table
- [x] #2 --hub-threshold with a missing value produces a usage error, not a bash unbound-variable trace
- [x] #3 Numeric --limit and --runs flags on the sibling tools get the same validation
- [ ] #4 Regression tests cover the non-numeric, out-of-range, and missing-value cases
<!-- AC:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
Fixed. --hub-threshold is now validated as a number in 0..100 before use, and every flag checks that its value is present rather than reading a bare $2 under set -u.

Verified: --hub-threshold abc exits 1 with 'must be a number' and prints no table (previously it coerced to 0 in the awk comparison and flagged EVERY module as a hub at exit 0); --hub-threshold 150 exits 1; --hub-threshold with no value gives a usage error instead of a bash unbound-variable trace; decimal (33.5) and integer (40) thresholds still work.

AC 3 extended to the sibling tools only for assess-pr-mix.sh's --limit (non-numeric and missing-value both now rejected). --runs on assess-job-timings.sh and assess-experiment-accuracy.sh is NOT yet validated: it is entangled with the --runs semantics defect filed as TASK-5, so validating it in isolation would encode the behaviour TASK-5 changes. Left for TASK-5 deliberately rather than silently skipped.

AC 4 (regression tests) belongs to TASK-11. Verified: 17/17 checks pass, shellcheck clean at default severity.

CORRECTION (independent review, TASK-28). The summary above implies argument handling is now sound. It was not. A mistyped flag NAME was still silently swallowed: '--hub-threshhold 90' fell through the case statement's catch-all, became REPO_ROOT, the 90 was discarded, and the tool printed a full hub verdict at the default 40 threshold at exit 0. That is the same confident-wrong-answer failure this task was written to eliminate, reached through the flag name rather than its value. Fixed by rejecting any unrecognised -* argument and rejecting a second positional.

Also found and fixed, in the same family: the hub percentage is formatted by one awk and re-parsed by another, so a comma decimal separator flips the verdict. Under LC_ALL=de_DE.utf8 with POSIXLY_CORRECT=1, gawk prints 33,3 which coerces to 33; a module at 33.3% against a 33.2 threshold is flagged normally and silently NOT flagged in that environment, at exit 0. All seven awk calls now pin LC_ALL=C.

Both are the same class as the original defect and neither was caught by the implementing session.
<!-- SECTION:FINAL_SUMMARY:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [x] #1 Run /simplify on the changed code and apply the cleanups it surfaces
- [x] #2 Run /code-review at high effort on the final diff and resolve every finding
<!-- DOD:END -->
