---
id: TASK-19
title: 'Derive, ground, or explicitly label the 40% hub threshold'
milestone: M4 - Evidence breadth
status: To Do
assignee: []
created_date: '2026-08-03 07:58'
labels: []
dependencies: []
priority: medium
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
assess-test-weight.sh defaults --hub-threshold to 40, and 40% is the number that decides the hub verdict, which in turn drives the disqualification logic in playbook/01-assess-first.md's decision table and the DISQUALIFIED verdicts in skills/ci-assessment/SKILL.md.

Nothing in the repository says where 40 comes from. It is not derived in the playbook, not attributed to either source discussion, and not sensitivity-tested. In the one worked example it does not matter much (48.6% clears it comfortably), which is exactly why the arbitrariness has gone unexamined.

This is the sharpest instance of the repository's n=1 limitation, because it is the one place a single project's shape is baked in as a default that will silently apply to every other project.

Do one of three things, in preference order:

1. Derive it. If the threshold can be grounded in something structural (the share above which the hub's closure necessarily covers most PRs, given a plausible PR distribution), state the derivation.
2. Ground it empirically. Run assess-test-weight.sh against a set of public Maven reactors and show where the distribution actually separates hub-dominated from evenly-spread projects.
3. Failing both, label it honestly as a heuristic starting point with no derivation, tell readers to run the sensitivity check themselves, and have the tool print the verdict at several thresholds so a project sitting near the line can see that it does.

Option 3 is acceptable and consistent with how this repository labels inference elsewhere. What is not acceptable is leaving an underived constant looking like a measured one.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 The origin of the 40% default is stated in playbook/01-assess-first.md
- [ ] #2 If it is a heuristic rather than a derived or measured value, it is labelled as such in the same terms the repository uses for other inferences
- [ ] #3 The tool surfaces the verdict at more than one threshold so a project near the line can see the sensitivity
- [ ] #4 skills/ci-assessment/SKILL.md's use of the threshold is consistent with whatever the playbook now states
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [ ] #1 Run /simplify on the changed code and apply the cleanups it surfaces
- [ ] #2 Run /code-review at high effort on the final diff and resolve every finding
<!-- DOD:END -->
