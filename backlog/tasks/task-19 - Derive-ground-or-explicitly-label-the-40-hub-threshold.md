---
id: TASK-19
title: 'Derive, ground, or explicitly label the 40% hub threshold'
status: Done
assignee: []
created_date: '2026-08-03 07:58'
updated_date: '2026-08-03 12:53'
labels: []
milestone: M4 - Evidence breadth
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
- [x] #1 The origin of the 40% default is stated in playbook/01-assess-first.md
- [x] #2 If it is a heuristic rather than a derived or measured value, it is labelled as such in the same terms the repository uses for other inferences
- [x] #3 The tool surfaces the verdict at more than one threshold so a project near the line can see the sensitivity
- [x] #4 skills/ci-assessment/SKILL.md's use of the threshold is consistent with whatever the playbook now states
<!-- AC:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
Option 2 attempted, honestly inconclusive, fell back to option 3 WITH the data published. The best outcome available: a negative result backed by real measurement rather than a label backed by nothing.

Measured nine public Maven reactors (ZooKeeper 92.6%, Camel 68.4%, Quarkus 57.2%, Strimzi 50.9%, Apicurio 48.6%, Infinispan 40.1%, Keycloak 37.8%, Flink 37.4%, Debezium 16.8%), each shallow-cloned with its commit recorded, and every total independently recomputed with a plain find that matched the tool exactly in all nine cases.

THE DATA DOES NOT SUPPORT 40, OR ANY OTHER SINGLE VALUE. The only wide gap in the distribution is 16.8 to 37.4. The default sits in the DENSEST cluster instead: four of nine fall inside an 11.2-point band straddling it, and three verdicts turn on its exact placement (Infinispan clears by 0.12 of a point, under four test files out of ~3000; Keycloak and Flink miss by under three). A data-driven cut from this sample would land in the empty 17-37 band, flag eight of nine, and empty the flag of information.

A CONFOUND FOUND ALONG THE WAY, and it is a tool limitation rather than a threshold one: three of the nine top rows are aggregates over many modules, not single modules. Camel's components spans 495 POMs and Quarkus's extensions spans 921. Drilling in, no single member is anywhere near the headline share, so NEITHER REACTOR HAS A HUB in Measurement 1's sense, yet the tool called both hub-dominated. Filed as TASK-39.

TWO CORRECTIONS TO THE AGENT'S OWN ACCOUNT, verified by the orchestrator:
1. It described Camel's components as 'a rolled-up category directory, not a module'. It HAS its own pom.xml, so the rollup happens through the tool's pom.xml branch (recursive count) rather than its category branch. The confound is real; the mechanism differs.
2. It reported the largest member inside components as 10.8%. A direct-children scan gives camel-spring-parent at 968 files, 7.4% of the 13150 total. The structural point stands either way (nothing approaches 68.4%), but the figure did not reproduce and should not be cited without re-deriving.

--sensitivity added, printing the flagged set at 25/30/35/40/45/50/60 plus the caller's threshold. Deliberately opt-in so default stdout stays byte-identical and the committed goldens still pin it; verified, 18 passed 0 failed. If always-on is preferred, it is one guard to delete plus a golden regeneration.

The skill now requires the ladder in Agent A's output, refuses to let a hub flag disqualify a technique on its own, and caps a ladder-sensitive hub verdict at confidence 25, which routes it to the appendix under the existing 80 filter.

This also delivers most of TASK-20's intent: the repository now has measurements from nine reactors rather than one.
<!-- SECTION:FINAL_SUMMARY:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [x] #1 Run /simplify on the changed code and apply the cleanups it surfaces
- [ ] #2 Run /code-review at high effort on the final diff and resolve every finding
<!-- DOD:END -->
