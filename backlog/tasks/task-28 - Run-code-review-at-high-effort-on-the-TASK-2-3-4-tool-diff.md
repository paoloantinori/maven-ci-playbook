---
id: TASK-28
title: Run /code-review at high effort on the TASK-2/3/4 tool diff
status: Done
assignee: []
created_date: '2026-08-03 08:12'
updated_date: '2026-08-03 08:40'
labels: []
milestone: M1 - Trustworthy measurements
dependencies: []
priority: high
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
TASK-2, TASK-3 and TASK-4 are functionally complete and verified (17/17 checks pass, shellcheck clean at default severity), but their shared definition-of-done item #2 is unmet: the review was a manual read-through by the implementing session rather than /code-review dispatched at high effort, because that session could not dispatch subagents. The box has been unticked on all three rather than left falsely green.

The three tasks share one diff across two files, so one review covers all of them:
  tools/assess-test-weight.sh  (<root> row and denominator fix; --hub-threshold validation; require_value)
  tools/assess-pr-mix.sh       (fetch_pr_files with rate-limit retry; listed/classified/dropped reporting; drop-rate warning; --limit validation)

Review the diff of those two files against their state at commit c4fdedd. Areas the manual pass flagged as worth a second, independent look:
  - the find/pipefail interaction guarded by [[ -d $REPO_ROOT/src/test ]], which is the class of bug that already bit this tool once
  - whether <root> participating in hub detection is the right call, and whether the label can collide with a real module
  - the rate-limit detection regex in fetch_pr_files, which pattern-matches gh stderr text and will silently stop retrying if gh rewords its messages
  - the shared errfile plus trap, and whether fetch_pr_files returning 0 with empty output is correctly distinguished from failure
  - the 10% DROP_RATE_WARN_PCT threshold, which is chosen, not derived
  - regex correctness of ^([0-9]+|[0-9]*\.[0-9]+)$ for the threshold

Resolve every finding. If a finding invalidates a claim in TASK-2, TASK-3 or TASK-4's final summary, correct that summary too rather than leaving the wrong account standing, per the standard playbook/03-experiments.md sets for this repository's own published numbers. On completion, tick DoD item #2 on all three tasks.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 The diff of tools/assess-test-weight.sh and tools/assess-pr-mix.sh against c4fdedd is reviewed at high effort by an independent reviewer, not the implementing session
- [x] #2 Every finding is resolved or explicitly recorded as accepted with a reason
- [x] #3 Any final summary on TASK-2, TASK-3 or TASK-4 invalidated by a finding is corrected
- [x] #4 DoD item 2 is ticked on TASK-2, TASK-3 and TASK-4
<!-- AC:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
Independent review completed. The code-review skill targets GitHub PRs and this branch has none, so the reviewer fell back to a rigorous manual review keeping the skill's structure: two independent read-only reviewers in parallel, every finding re-demonstrated before acceptance.

Result: NOT a clean review. Four critical and three major findings, all fixed, all with reproductions.

CRITICAL: a double-count regression introduced by the TASK-2 diff itself (root with src/test/resources fixture poms, wrong denominator plus lost hub verdict); gh pr list failure reported as an empty window at exit 0; an invalid config regex silently misclassifying every PR to a 0% beneficiary verdict at exit 0; an unreadable module silently dropped from the count.

MAJOR: the find/pipefail class still live in every counting pipeline, since the [[ -d ]] guard covers a missing path but not an unreadable one; a mistyped flag NAME silently swallowed into REPO_ROOT; numeric locale flipping the hub verdict because a percentage is formatted by one awk and re-parsed by another.

Orchestrator independently reproduced the three most load-bearing findings before accepting them, comparing pre-diff and current behaviour side by side. All confirmed.

The reviewer also correctly refuted five claims in TASK-2, TASK-3 and TASK-4's final summaries. Those have been corrected in place per playbook/03-experiments.md's own standard rather than left standing.

Deliberately left unfixed and recorded: integer truncation on the two headline percentages (TASK-6), source-based config loading (TASK-21), no -- end-of-options handling, and a module name containing a literal tab corrupting the tab-delimited intermediate.

On the rate-limit grep, the reviewer verified rather than assumed: gh documents only four exit codes, so a rate limit is indistinguishable from a 404 by status and exit codes are not a better signal. Both of GitHub's message families contain the matched substring, and the failure mode on a reword is benign (the PR becomes a counted, printed DROPPED(api), never a quiet wrong percentage). Grep kept, reasoning documented.

DoD item 2 is now genuinely satisfied for TASK-2, TASK-3 and TASK-4, and has been ticked on all three.
<!-- SECTION:FINAL_SUMMARY:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [x] #1 Run /simplify on the changed code and apply the cleanups it surfaces
- [x] #2 Run /code-review at high effort on the final diff and resolve every finding
<!-- DOD:END -->
