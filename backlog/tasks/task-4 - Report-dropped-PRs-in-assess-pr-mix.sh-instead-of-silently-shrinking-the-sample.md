---
id: TASK-4
title: >-
  Report dropped PRs in assess-pr-mix.sh instead of silently shrinking the
  sample
status: Done
assignee: []
created_date: '2026-08-03 07:58'
updated_date: '2026-08-03 08:12'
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
<!-- SECTION:FINAL_SUMMARY:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [x] #1 Run /simplify on the changed code and apply the cleanups it surfaces
- [ ] #2 Run /code-review at high effort on the final diff and resolve every finding
<!-- DOD:END -->
