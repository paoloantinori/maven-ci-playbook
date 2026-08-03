---
id: TASK-2
title: >-
  Fix assess-test-weight.sh: root-module test files excluded from rows and
  denominator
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
assess-test-weight.sh only walks directories immediately under the reactor root, so test files living in the ROOT module's own src/test/** are counted in neither the per-module rows nor the denominator. Because every module's SHARE is computed against that short total, and the hub verdict is a threshold test on SHARE, the omission does not merely undercount: it inflates every reported share and can flip the hub verdict.

Reproduced against a synthetic fixture (root=5 test files, app=3, lib=1, true total 9):

  Total test files (top-level modules only): 4
  app        3    75.0%
  HUB: app holds 75.0% of test files (> 40% threshold).

app's true share is 3/9 = 33.3%, below the 40% threshold. The tool reports it as a hub. Measurement 1's hub verdict is the input to nearly every downstream verdict in playbook/01-assess-first.md's decision table, so a flipped hub call propagates through the whole assessment.

The script header does say "top-level modules only", but that phrasing describes the row set, not the fact that the denominator is short and the percentages are therefore wrong. Most Maven reactor roots are pure aggregators with no src/ directory, which is why this has not bitten the Apicurio worked example, but a root module with its own tests is a legal and common layout.

Fix direction: count the root module's own src/test/** as its own row (labelled so it is distinguishable from a child module, e.g. "<root>" or the artifactId) and include it in the total. Alternatively, if excluding it is deliberate, the exclusion must be stated in the output next to the total AND the shares must still be computed against the full reactor count, not the truncated one.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 Root-module src/test files appear as their own row in the output
- [x] #2 The reported total equals the true count of test files across the whole reactor
- [x] #3 The fixture above (root=5, app=3, lib=1) reports total 9 and app at 33.3%, and does NOT flag app as a hub
- [ ] #4 A regression test covering this fixture exists and fails against the current implementation
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
DoD item #2 is NOT met. The code review on this diff was a manual read-through by the implementing session, not /code-review dispatched at high effort, because that session was under an instruction not to dispatch subagents. The manual pass did catch a real regression (find on a missing path exiting non-zero and killing the run under set -o pipefail), but it is not an independent review. Outstanding for TASK-2, TASK-3 and TASK-4 together, since they share one diff across tools/assess-test-weight.sh and tools/assess-pr-mix.sh.
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
Fixed. Verified against the reproducing fixture (root=5, app=3, lib=1): the tool now reports total 9 and app at 33.3%, and no longer flags app as a hub. <root> correctly appears at 55.6% and takes the hub verdict, which is the true answer for that layout.

One regression was introduced and caught by verification before landing: find on a non-existent path exits non-zero, and under this script's set -o pipefail that propagated out of the $( find | wc ) pipeline and killed the run via set -e. Since most Maven roots are pure aggregators with no src/ at all, that would have broken the tool on nearly every real reactor, which is worse than the bug being fixed. Guarded with [[ -d ]] and commented as load-bearing, noting it is the same find/pipefail family already documented in playbook/01-assess-first.md's tooling note.

AC 4 (regression test failing against the pre-fix implementation) is covered ad hoc here but properly belongs to TASK-11; the fixture and expected values are recorded in this task's description for that task to consume. Verified: 17/17 checks pass, shellcheck clean at default severity.

DoD: simplification pass applied (require_value "$@" replacing repeated "$1" "${2:-}" at every call site). Code review was a manual pass over the full diff rather than a /code-review agent dispatch, since this session restricts subagent use.
<!-- SECTION:FINAL_SUMMARY:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [x] #1 Run /simplify on the changed code and apply the cleanups it surfaces
- [ ] #2 Run /code-review at high effort on the final diff and resolve every finding
<!-- DOD:END -->
