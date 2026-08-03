---
id: TASK-27
title: Decide and document the Gradle scope boundary
status: Done
assignee: []
created_date: '2026-08-03 07:58'
updated_date: '2026-08-03 12:25'
labels: []
milestone: M6 - Adoption
dependencies: []
priority: medium
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
The repository is titled "Maven CI Playbook" and every tool assumes Maven layout (pom.xml detection, src/test/** counting, dependency:tree). But the technique catalog draws on a 44-project survey explicitly described as "Java/Maven/Gradle", cites Gradle-specific tooling (GIB-style tools ported from Bazel/Gradle, the autonomousapps dependency-analysis-gradle-plugin), and playbook/02-techniques.md's cache-key pitfall generalises itself to "any hashFiles glob plus download-artifact combination (Node's package-lock.json, Gradle's *.gradle*, Go's go.sum)".

So the prose reaches beyond Maven while the tools do not, and nothing states where the boundary is. A Gradle reader currently cannot tell whether the method applies to them with different tooling, or not at all.

Decide and write it down. Three defensible positions:

1. Maven only. Say so in the README, and mark the cross-ecosystem generalisations in the catalog as commentary rather than supported scope.
2. Method is ecosystem-neutral, tooling is Maven. Document what each measurement means for Gradle and what instrument would take it, without shipping the instrument. This is probably the best value for the effort, since Measurements 3 and 4 are already build-tool-agnostic (they read GitHub Actions data, not the build) and only 1 and 2 are Maven-specific.
3. Support Gradle. Significantly more work, and not obviously warranted from one Maven-based evidence set.

Recommend option 2. Whichever is chosen, the point is that the scope boundary should be explicit rather than left for the reader to discover by running a tool against a Gradle repo and watching it exit on the missing pom.xml.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 README states explicitly which build ecosystems are in scope for the method and which for the tools
- [ ] #2 Measurements 3 and 4 are identified as build-tool-agnostic, since they read CI data rather than the build
- [ ] #3 Cross-ecosystem claims in the technique catalog are consistent with the stated scope
- [ ] #4 assess-test-weight.sh's error on a non-Maven repo points to the scope statement
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [ ] #1 Run /simplify on the changed code and apply the cleanups it surfaces
- [ ] #2 Run /code-review at high effort on the final diff and resolve every finding
<!-- DOD:END -->

## Final Summary
Landed in commit 6fc0f5b. playbook/02-techniques.md now states the ecosystem scope explicitly: 44 projects surveyed, figures measured on one Maven project, instruments Maven-specific, applicability conditions ecosystem-neutral.
