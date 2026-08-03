---
id: TASK-23
title: Add dependabot for GitHub Actions and consider pinning shellcheck
status: Done
assignee: []
created_date: '2026-08-03 07:58'
updated_date: '2026-08-03 08:41'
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
- [x] #1 .github/dependabot.yml exists with a github-actions entry on a monthly schedule
- [x] #2 The existing SHA pin and permissions block are preserved
- [x] #3 A decision on pinning the shellcheck version is recorded, either way
- [x] #4 The workflow still passes after the change
<!-- AC:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
Added .github/dependabot.yml with a github-actions entry on a monthly schedule. The actions/checkout SHA pin and permissions: contents: read are untouched, confirmed by diff.

ShellCheck pinning decision: DO NOT PIN, print the version instead. Reasoning recorded in CONTRIBUTING.md under 'Linting and CI' and pointed at from a workflow comment. Every pinning route costs more than the drift it prevents: a third-party action adds a supply-chain edge to a workflow that currently runs one first-party action with no secrets, and a checksummed tarball or pinned container image creates a second pin Dependabot does not maintain, recreating the exact aging-pin problem this task exists to close. The drift's real cost is attribution rather than correctness, so the step now runs shellcheck --version first, making a runner-image upgrade an attributable change rather than a silent one. A revisit trigger is stated explicitly.

Verified: ubuntu-24.04 ships ShellCheck 0.9.0 as of image 20260720.247.2; local is 0.11.0; Ubuntu 26.04 is in public preview so ubuntu-latest will move.

actionlint is not installed here, so validation was python3 plus PyYAML (both files parse, dependabot schema fields asserted) and yamllint -d relaxed, clean. All three CI steps were also run locally and pass.
<!-- SECTION:FINAL_SUMMARY:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [x] #1 Run /simplify on the changed code and apply the cleanups it surfaces
- [x] #2 Run /code-review at high effort on the final diff and resolve every finding
<!-- DOD:END -->
