---
id: TASK-33
title: Independent code review of tools/assess-dependency-closure.sh
status: Done
assignee: []
created_date: '2026-08-03 08:47'
updated_date: '2026-08-03 12:25'
labels: []
milestone: M3 - Close the Measurement 2 gap
dependencies: []
priority: medium
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
TASK-13 delivered tools/assess-dependency-closure.sh and satisfied DoD item 1 with a manual cleanup pass, but DoD item 2 (/code-review at high effort) was not run. The tool has had no independent review.

It warrants one more than the average addition here, because it is the most complex script in the repo (three Maven invocations, log-format parsing, cross-checked counts, a three-valued exit code) and because it is now the input to Measurement 3's config, so a defect propagates into the beneficiary ceiling.

Specific areas worth an adversarial look:
- It parses Maven's human-readable log output: the '---< groupId:artifactId >---' banner, the '  from <path>/pom.xml' line, the Reactor Build Order block, and the '[n/N]' counter. Every one of those is a format that can change between Maven versions. The tool claims to fail with an explicit message when the lines are absent; verify that, and verify the cross-check actually catches a mismatch rather than passing vacuously.
- The truncation detection greps for a specific 'transitive dependencies (if any) will not be available' warning. Check what happens for other silent-truncation warnings, and whether exit 2 is correctly distinguished from exit 1 by any caller.
- --hub auto-detection shells out to assess-test-weight.sh and parses its HUB: line, which couples two tools through a human-readable format. That coupling is now load-bearing.
- The hop-count arithmetic, since the tool's own report contradicted the playbook on exactly this and the tool is presumed right.
- --profile SPEC passes a value verbatim to mvn when it starts with a dash. Check for injection or quoting hazards.

Verify empirically against the checkout at /home/pantinor/data/repo/work/apicurio-registry (read only) and against synthetic fixtures. Do not accept the tool's own report as evidence.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 The tool is reviewed at high effort by a reviewer independent of the one that wrote it
- [ ] #2 Every finding is demonstrated with a reproduction, not asserted
- [ ] #3 Log-format parsing is tested against absent and malformed input, not only the happy path
- [ ] #4 DoD item 2 is ticked on TASK-13 when complete
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [ ] #1 Run /simplify on the changed code and apply the cleanups it surfaces
- [ ] #2 Run /code-review at high effort on the final diff and resolve every finding
<!-- DOD:END -->

## Final Summary
Landed in commit 1687dca. Four wrong-answer paths fixed: space-in-name hub capture, <root> sentinel, duplicate-artifactId tree-section disambiguation, repo-external module path recursion.
