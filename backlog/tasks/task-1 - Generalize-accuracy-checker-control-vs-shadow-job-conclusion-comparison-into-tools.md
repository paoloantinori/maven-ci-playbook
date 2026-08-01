---
id: TASK-1
title: >-
  Generalize accuracy checker (control vs shadow job-conclusion comparison) into
  tools/
status: To Do
assignee: []
created_date: '2026-08-01 20:38'
labels: []
dependencies: []
ordinal: 1000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
assess-job-timings.sh generalized the timing half of Apicurio Registry's scripts/scalpel-timing-history.sh and scripts/scalpel-accuracy-check.sh pattern, but not the accuracy half. scripts/scalpel-accuracy-check.sh compares control-group vs shadow-group job *conclusions* (not just durations) across historical gh run history to catch false negatives (shadow passes where control fails) and noise (shadow fails where control passes), and is hardcoded to Scalpel's specific job-naming convention (job names containing 'Scalpel' vs plain 'Unit Tests /'). A v2 tools/assess-experiment-accuracy.sh should accept two arbitrary job-name-pattern arguments (control-pattern, shadow-pattern) instead of Scalpel's naming convention, so playbook/03-experiments.md's 'accuracy metric is primary, not timing' step has a reusable tool the way Measurements 1, 3, and 4 already do. See playbook/03-experiments.md and case-studies/scalpel-affected-modules.md for the sourced pattern this generalizes.
<!-- SECTION:DESCRIPTION:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [ ] #1 Run /simplify on the changed code and apply the cleanups it surfaces
- [ ] #2 Run /code-review at high effort on the final diff and resolve every finding
<!-- DOD:END -->
