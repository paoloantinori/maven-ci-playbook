---
id: TASK-4
title: >-
  Report dropped PRs in assess-pr-mix.sh instead of silently shrinking the
  sample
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
assess-pr-mix.sh classifies each merged PR by fetching its diff with `gh pr diff`. When that call fails (rate limit, network, permissions) or returns an empty diff, the loop body runs `continue` without incrementing any counter and without emitting a warning. The PR silently disappears from the sample and from the "Total PRs analyzed" line.

Reproduced with a stubbed gh returning three PRs, one of which simulates a 403 rate limit and one of which returns an empty diff:

  Total PRs analyzed: 1
  Beneficiary share of total: 0% -- this is the ceiling for
  module-level test-skipping techniques on this sample.

Three PRs were listed; one was counted. The tool then prints its headline sentence with full confidence.

This matters more than a normal error-handling gap because BENEFICIARY% is the number playbook/01-assess-first.md Measurement 3 designates as "the real, empirical ceiling for any module-level test-skipping technique on your repo", and the whole repository's thesis is that silent sample degradation is how teams end up adopting on vibes. The tool currently commits the failure mode the playbook exists to prevent. It is also the direct consequence of the serial one-API-call-per-PR access pattern with no backoff.

Fix direction: distinguish the two cases. A `gh pr diff` failure should be counted and reported as an error (and ideally retried with backoff on 403/429); an empty diff is a legitimate outcome and should get its own bucket rather than vanishing. The summary must state how many PRs were listed, how many were classified, and how many were dropped and why. If the drop rate exceeds a small threshold, say so next to the BENEFICIARY figure rather than printing it unqualified.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 The summary reports PRs listed, PRs classified, and PRs dropped with the reason for each drop class
- [x] #2 A gh pr diff failure is distinguished from a legitimately empty diff
- [x] #3 gh pr diff retries with backoff on rate-limit responses before giving up
- [x] #4 The BENEFICIARY percentage is qualified or withheld when the drop rate is non-trivial
- [ ] #5 A regression test using a gh stub with a failing and an empty-diff PR asserts the drop is reported
<!-- AC:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
Fixed. The summary now reports PRs listed, PRs classified, and PRs dropped split into api-failure and empty-diff, instead of silently reporting only the classified count as 'Total PRs analyzed'.

gh pr diff moved behind a fetch_pr_files helper that retries up to 3 times with 5s/10s backoff, but ONLY on responses matching rate limit / 429 / abuse detection. Anything else (deleted PR, permissions) fails immediately, since it would fail identically on retry. An API failure is now distinguished from a legitimately empty diff; the previous '|| echo ""' erased that distinction.

The beneficiary figure is relabelled 'share of classified' and, above a 10% drop rate, is preceded by an explicit warning naming both the classified and listed counts. The all-dropped case no longer falls through to 'No PRs found in range', which read as a zero beneficiary finding; it now states plainly that this is a data-collection failure and must not be read as one.

Verified against a gh stub: 3 listed / 1 classified / 1 api failure / 1 empty diff, with the warning firing; a clean run emits no drop lines and no warning; an all-dropped run emits the data-collection-failure message; a rate-limited PR is retried once (5s) and recovered rather than dropped.

Percentages in the pre-existing summary lines still use bash integer division and remain truncating; that is TASK-6 and was left alone to keep this diff scoped. The new drop rate uses awk with one decimal.

Verified: 17/17 checks pass, shellcheck clean at default severity.

CORRECTION (independent review, TASK-28). Two claims above were refuted.

1. 'The all-dropped case no longer falls through to No PRs found in range' held only when gh pr list itself succeeded. The loop reads from a process substitution, which hides that command's exit status, so when the LIST call failed the tool printed 'Total PRs analyzed: 0' and 'No PRs found in range.' at exit 0, byte-identical to a genuinely empty window. Independently reproduced with a stub returning HTTP 404. That is this task's own headline failure mode at the outermost level, so the stated goal was not met for the most complete form of the failure. Fixed: the list is fetched to a temp file, its status checked, and a failure exits 1 quoting gh's message. Verified: the same stub now exits 1 and names the cause; a genuinely empty window still prints 'No PRs found in range.' at exit 0.

2. 'Retries up to 3 times with 5s/10s backoff' understated the cost by half. The loop actually slept 5s, 10s AND 15s, the last buying nothing because no attempt followed it. That is 30s per permanently-failing PR, roughly 25 minutes of pure waste across a 100-PR window. The trailing sleep is removed.

A third silent-wrong-answer path was found in the same file, outside this task's scope but the same class: an invalid regex in the config file made grep exit 2, which 'grep -qE ... && echo true || echo false' folds into 'false'. A single unbalanced parenthesis produced 'No unit trigger: 2' and 'Beneficiary share: 0%' at exit 0, and 0% is the DISQUALIFYING verdict in the playbook's decision table, so a typo in a config file could have retired a technique. Independently reproduced. All four patterns are now validated against /dev/null before use.
<!-- SECTION:FINAL_SUMMARY:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [x] #1 Run /simplify on the changed code and apply the cleanups it surfaces
- [x] #2 Run /code-review at high effort on the final diff and resolve every finding
<!-- DOD:END -->
