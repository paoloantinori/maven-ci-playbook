---
id: TASK-13
title: Add tools/assess-dependency-closure.sh for Measurement 2
status: Done
assignee: []
created_date: '2026-08-03 07:58'
updated_date: '2026-08-03 08:46'
labels: []
milestone: M3 - Close the Measurement 2 gap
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
- [x] #1 The tool reports direct compile-scope, direct test-scope, and transitive-only closure members with hop counts, separately
- [x] #2 It reports the default and profile-activated reactor module counts from Reactor Build Order output, not an estimate
- [x] #3 It reports the closure as a fraction of the reactor
- [x] #4 The hub module defaults to the module assess-test-weight.sh flags
- [x] #5 It refuses to run and says why when the reactor does not build, rather than emitting a partial closure
<!-- AC:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
tools/assess-dependency-closure.sh created. --hub defaults to whatever assess-test-weight.sh flags (it parses the sibling's HUB: line), so Measurements 1 and 2 chain without a human copying a module name; it refuses rather than guesses when zero or several hubs are flagged, or when the hub is a category directory with no pom.xml. Three Maven runs, all forced to -T1 -B to avoid the documented log-interleaving pitfall. Reactor counts come from Reactor Build Order and are cross-checked against Maven's own [n/N] counter, failing hard on mismatch. Exit 0 complete, 1 refused, 2 report printed but tree truncated.

A REAL TOOL BEHAVIOUR DISCOVERED: dependency:tree exits 0 while SILENTLY TRUNCATING. On this reactor two upstream POMs (handlebars, handlebars-helpers) are invalid, so their transitive dependencies are unavailable, and nothing in the exit code says the tree is short. The tool now detects the warning, prints an unmissable block and exits 2, which means it exits 2 on the reference repo by design. For this repo the closure is not actually short (neither POM declares an io.apicurio dependency), which is the manual check the message tells you to run.

FIVE DISAGREEMENTS WITH playbook/01-assess-first.md MEASUREMENT 2, all determined against the live checkout rather than by adjusting the tool. Three verified independently by the orchestrator:
1. The -Dfull enumeration is stale (counts 57/67 are right). cli, distro (+2) and docs (+2) are in the DEFAULT reactor. CONFIRMED: they sit in a 'non-essential' profile activated by !local, so active unless -Dlocal is passed, and they ALSO appear in the 'full' profile's list, which Maven dedupes. That is exactly how the enumeration could look right while being wrong. The real 10 additions are go-sdk, mcp, the 4 operator modules, console-plugin/backend, and utils/{exportConfluent,extra-tests,flink}.
2. schema-resolver is 4 hops, not 3. The playbook's own printed chain has 4 edges.
3. 'the other 13 schema-util-* artifacts' is 14. CONFIRMED: the playbook's own next line enumerates 14 names.
4. 'the closure is still narrow relative to the reactor' is CONTRADICTED by measurement: 41 of 57 default-reactor modules, 71.9%. The decision table puts 'closure covers most of the reactor' in the DISQUALIFIES column, so the direction of the conclusion survives but the stated reason does not. This is the sentence a reader takes away and it is wrong.
5. tools/pr-mix-config.example.conf biases Measurement 3. Its comment claims the closure excludes serdes/. CONFIRMED FALSE: app/pom.xml declares apicurio-registry-{avro,protobuf,jsonschema}-serde-kafka and avro-serde-pulsar at TEST scope, all direct. HUB_CLOSURE_PATTERNS also omits contracts-rules/ and the 5 utils/* members, so 15 of 40 closure members go unmatched and would classify BENEFICIARY instead of HUB_AFFECTED, inflating the ceiling. The published worked example is unaffected only because its sample happened to contain zero serdes PRs. The correct pattern needs serdes/(generic|kafka|pulsar)/, since serdes/nats/avro-serde genuinely is outside.

Also demonstrated the playbook's 'profiles change graph shape' claim as a measurement: under -Dlocal the reactor drops to 37 modules and app's direct test-scope deps fall from 9 to 3.

DoD item 2 (/code-review) NOT run; this tool has had no independent review. Filed as follow-up.
<!-- SECTION:FINAL_SUMMARY:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [x] #1 Run /simplify on the changed code and apply the cleanups it surfaces
- [ ] #2 Run /code-review at high effort on the final diff and resolve every finding
<!-- DOD:END -->
