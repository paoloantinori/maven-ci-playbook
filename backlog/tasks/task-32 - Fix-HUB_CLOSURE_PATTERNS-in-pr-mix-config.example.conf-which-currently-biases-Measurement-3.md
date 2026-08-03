---
id: TASK-32
title: >-
  Fix HUB_CLOSURE_PATTERNS in pr-mix-config.example.conf, which currently biases
  Measurement 3
milestone: M3 - Close the Measurement 2 gap
status: To Do
assignee: []
created_date: '2026-08-03 08:47'
labels: []
dependencies: []
priority: high
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
tools/assess-dependency-closure.sh (TASK-13) found that tools/pr-mix-config.example.conf misstates apicurio-registry's hub closure, and the orchestrator independently confirmed the central claim.

The file's comment asserts the closure 'excludes serdes/ and distro/, which trigger unit tests elsewhere in the reactor but are not in app's own closure'. distro/ is genuinely outside. serdes/ is NOT: app/pom.xml declares apicurio-registry-avro-serde-kafka, apicurio-registry-protobuf-serde-kafka, apicurio-registry-jsonschema-serde-kafka and apicurio-registry-avro-serde-pulsar, all DIRECT and all at test scope, with 4 more serde modules arriving transitively.

HUB_CLOSURE_PATTERNS also omits contracts-rules/ and the 5 utils/* closure members. In total 15 of the 40 closure members go unmatched, and every one of them would classify as BENEFICIARY rather than HUB_AFFECTED, which INFLATES the beneficiary ceiling. That is the number the playbook designates as deciding adoption, so the error pushes toward adopting a technique the measurement should disqualify.

The published worked example is not affected, because its 40-PR sample happened to contain zero serdes source PRs, but the bug is live for anyone re-running the tool today. Say this explicitly rather than quietly fixing the pattern; a config that silently biased a headline number is exactly the kind of thing this repo documents rather than hides.

Note the correct pattern is serdes/(generic|kafka|pulsar)/ and NOT a blanket serdes/, because serdes/nats/avro-serde genuinely is outside app's closure. A blanket pattern would trade an under-match for an over-match.

Derive the corrected pattern by running tools/assess-dependency-closure.sh rather than by hand-editing the regex, which is the whole point of that tool existing and is what TASK-14 will automate.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 HUB_CLOSURE_PATTERNS matches all 40 closure members and does not match serdes/nats or distro/
- [ ] #2 The pattern is derived from assess-dependency-closure.sh output, not hand-edited
- [ ] #3 The file's comments state which members were previously unmatched and which direction the error biased the ceiling
- [ ] #4 The playbook's Measurement 3 worked example carries a note that its sample is unaffected but the config was wrong
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [ ] #1 Run /simplify on the changed code and apply the cleanups it surfaces
- [ ] #2 Run /code-review at high effort on the final diff and resolve every finding
<!-- DOD:END -->
