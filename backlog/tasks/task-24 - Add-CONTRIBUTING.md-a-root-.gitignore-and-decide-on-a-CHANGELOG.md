---
id: TASK-24
title: 'Add CONTRIBUTING.md, a root .gitignore, and decide on a CHANGELOG'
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
The repository has no CONTRIBUTING.md, no root .gitignore, and no CHANGELOG.md.

CONTRIBUTING matters more here than in a typical repository, because the contribution bar is unusual and currently only implicit. Reading the docs, the standards are visible: measurements over assertions, inference labelled as inference, source conflicts surfaced rather than resolved, published numbers corrected in place where they were published, negative results published with their supporting data. A contributor cannot be expected to infer that from the prose. Write it down, and reference the concrete precedents (the -T0.5C versus -T1C conflict, the 4.5h/week retraction, the preserved wrong prediction in the Quarkus case study) as worked examples of the standard.

The .gitignore gap is small but real: .remember/ is currently untracked only because of a nested .gitignore inside it, which is fragile. A root .gitignore should cover it explicitly along with the usual editor and OS noise, plus any test output directory the M2 harness introduces.

CHANGELOG is optional. The README calls the current state "a v1 extraction", so if versioned releases are intended, start it now while there are three commits to record.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 CONTRIBUTING.md states the evidentiary standard with concrete precedents from the existing documents
- [x] #2 A root .gitignore covers .remember/, editor and OS noise, and any test output directory
- [x] #3 A decision on whether to keep a CHANGELOG is recorded, either way
- [x] #4 Nothing currently tracked becomes ignored by the new .gitignore
<!-- AC:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
CONTRIBUTING.md states seven rules, each with a Precedent block citing where the repo already does it rather than asserting the rule bare: measurements over assertions with the source labelled; inference labelled as inference; source conflicts surfaced not silently resolved (the -T0.5C versus -T 1C conflict); recompute headline numbers from the raw population (the 4.5h/week figure that passed a fact-check and was still wrong, corrected to 99.8h/week from all 1526 runs); correct published numbers in place; finish the diagnosis, since one defect is one defect (the stale 49.4% and stale 615 being a single dropped-denominator defect, and the 46% noise rate root-caused to one test-jar mechanism rather than averaged); publish negative results including your own wrong predictions. It also documents prose conventions, PR expectations, the Backlog.md workflow, and translates backlog/config.yml's definition_of_done for a contributor who does not have /simplify and /code-review.

Root .gitignore added. Proof it hides nothing tracked: git ls-files is byte-identical before and after (43 paths), git ls-files -c -i --exclude-standard returns zero entries, and git check-ignore over every tracked path matches nothing. .remember/ is now ignored by the root rule rather than by the fragile nested file.

CHANGELOG.md: yes, keep one. The generic argument is weak at four commits, but a repo-specific one is strong. This repository's distinguishing practice is correcting published figures, and there was no single place where a reader who copied a number could learn it had moved. The file adds a 'Corrected' section type on top of Keep a Changelog, each entry naming the old figure, the new figure and the defect, with the source document staying authoritative. Headings are dates rather than versions, because no git tag exists and manufacturing a v1 the repo never cut would itself be a fabrication; the file records how headings become semver if releases are tagged.

TWO ITEMS FOR A HUMAN:
1. CONTRIBUTING.md ends with a TODO(maintainer) HTML comment where a security contact belongs. The prose states plainly that no security contact is published yet and that SECURITY.md is TASK-22. Nothing invented.
2. The CHANGELOG does not yet cover the other agents' in-flight work. The orchestrator must extend it before the final commit.

Defect found, not fixed: the no-em-dash CI step has no exemption mechanism, so a Markdown file cannot quote U+2014 even to document the rule. CONTRIBUTING names it by code point as a workaround. Filed separately.
<!-- SECTION:FINAL_SUMMARY:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [x] #1 Run /simplify on the changed code and apply the cleanups it surfaces
- [x] #2 Run /code-review at high effort on the final diff and resolve every finding
<!-- DOD:END -->
