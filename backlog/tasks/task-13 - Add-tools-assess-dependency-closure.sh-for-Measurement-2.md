---
id: TASK-13
title: Add tools/assess-dependency-closure.sh for Measurement 2
milestone: M3 - Close the Measurement 2 gap
status: To Do
assignee: []
created_date: '2026-08-03 07:58'
labels: []
dependencies: []
priority: high
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Measurement 2 (module dependency closure shape) is the only one of the four measurements with no tool. playbook/01-assess-first.md acknowledges this and argues the shape is project-specific enough that a manual `mvn dependency:tree` is the right instrument.

That reasoning holds for interpreting the graph, but not for gathering it, and the gap has a concrete cost: Measurement 3 cannot run without Measurement 2's output. assess-pr-mix.sh requires HUB_CLOSURE_PATTERNS, which a human or an agent must hand-derive from dependency:tree output. skills/ci-assessment/SKILL.md makes this explicit, warning Agent B not to fabricate a script run and warning Agent C not to reuse the example config. The manual step between measurements 2 and 3 is the pipeline's weakest link and the one most likely to be quietly skipped by copying the Apicurio example config, which the skill separately identifies as measuring nothing about the target repo.

Build tools/assess-dependency-closure.sh wrapping `mvn dependency:tree -Dscope=test -pl <hub> -am`, and answering the three questions playbook/01-assess-first.md fixes for this measurement:

1. which modules the hub depends on at test scope, not just compile scope
2. whether a build profile adds modules or dependencies invisible in the default reactor (accept a --profile flag and diff the two reactor module lists from `mvn validate`'s Reactor Build Order)
3. what fraction of the reactor sits inside the hub's closure once both are counted

Output must separate direct compile-scope, direct test-scope, and transitive-only members with hop counts, since the playbook is explicit that collapsing direct and transitive into one list destroys the distinction that decides whether a one-hop pom edit changes the closure.

Take the hub module as an argument, defaulting to whatever assess-test-weight.sh flags, so the 1 to 2 chain composes.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 The tool reports direct compile-scope, direct test-scope, and transitive-only closure members with hop counts, separately
- [ ] #2 It reports the default and profile-activated reactor module counts from Reactor Build Order output, not an estimate
- [ ] #3 It reports the closure as a fraction of the reactor
- [ ] #4 The hub module defaults to the module assess-test-weight.sh flags
- [ ] #5 It refuses to run and says why when the reactor does not build, rather than emitting a partial closure
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [ ] #1 Run /simplify on the changed code and apply the cleanups it surfaces
- [ ] #2 Run /code-review at high effort on the final diff and resolve every finding
<!-- DOD:END -->
