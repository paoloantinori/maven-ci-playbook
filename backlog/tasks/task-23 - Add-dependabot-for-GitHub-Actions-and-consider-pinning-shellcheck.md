---
id: TASK-23
title: Add dependabot for GitHub Actions and consider pinning shellcheck
status: To Do
assignee: []
created_date: '2026-08-03 07:58'
updated_date: '2026-08-03 08:12'
labels: []
milestone: M5 - Supply chain and repo hygiene
dependencies: []
priority: medium
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
.github/workflows/ci.yml pins actions/checkout to a full commit SHA (3d3c42e5aac5ba805825da76410c181273ba90b1, v7.0.1), which is the correct practice and better than most repositories manage. It also sets `permissions: contents: read` and uses no secrets and no pull_request_target trigger. The security posture of the workflow is good.

The gap is maintenance: a pinned SHA does not update itself, and there is no dependabot configuration, so the pin will silently age. The failure mode is not dramatic (an old checkout action keeps working) but it does mean security fixes in the action never arrive, and the pin becomes progressively harder to review the further it drifts.

Add .github/dependabot.yml with a github-actions ecosystem entry on a monthly schedule. Monthly rather than weekly: this repository has three commits and a low change rate, so weekly PRs would be noise.

While in the file, consider whether the shellcheck invocation should also pin a version, since CI currently uses whatever shellcheck the runner image ships and a runner image update could change which findings appear.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 .github/dependabot.yml exists with a github-actions entry on a monthly schedule
- [ ] #2 The existing SHA pin and permissions block are preserved
- [ ] #3 A decision on pinning the shellcheck version is recorded, either way
- [ ] #4 The workflow still passes after the change
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [ ] #1 Run /simplify on the changed code and apply the cleanups it surfaces
- [ ] #2 Run /code-review at high effort on the final diff and resolve every finding
<!-- DOD:END -->
