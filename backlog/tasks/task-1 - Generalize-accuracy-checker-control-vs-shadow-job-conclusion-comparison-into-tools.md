---
id: TASK-1
title: >-
  Generalize accuracy checker (control vs shadow job-conclusion comparison) into
  tools/
status: Done
assignee: []
created_date: '2026-08-01 20:38'
updated_date: '2026-08-02 07:19'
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
- [x] #1 Run /simplify on the changed code and apply the cleanups it surfaces
- [x] #2 Run /code-review at high effort on the final diff and resolve every finding
<!-- DOD:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
Added tools/assess-experiment-accuracy.sh, generalizing Apicurio Registry's scalpel-accuracy-check.sh. Takes --control-pattern and --shadow-pattern regexes (instead of Scalpel's hardcoded naming), scans the last N completed runs of a workflow, pairs control vs shadow jobs within each run by stripping the matched leading prefix to form a join key, and classifies each pair as MATCH / FALSE_NEGATIVE (shadow pass, control fail) / NOISE (shadow fail, control pass). Reads existing gh run history only (no new CI compute), matching the conventions of the sibling tools (assess-job-timings.sh, assess-pr-mix.sh, assess-test-weight.sh). Wired into playbook/03-experiments.md (the "What this playbook generalizes" section now names all three patterns) and case-studies/scalpel-affected-modules.md, replacing the former "not generalized / tracked as backlog" language. DoD met: ran /simplify (applied 6 cleanups: dead dedup removal, allow-list over deny-list, 2x2 classification dict, collapsed matching loop, anchored make_key, dropped redundant alias) and a high-effort code review that found and fixed 3 silent-misclassification bugs (duplicate-key clobber flipping FALSE_NEGATIVE->MATCH, empty-string key drop, overlapping-pattern mis-bucketing) plus documented the Python-regex escaping requirement. All fixes empirically verified against a stubbed gh.
<!-- SECTION:FINAL_SUMMARY:END -->
