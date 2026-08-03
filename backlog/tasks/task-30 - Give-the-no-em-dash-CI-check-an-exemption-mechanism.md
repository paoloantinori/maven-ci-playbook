---
id: TASK-30
title: Give the no-em-dash CI check an exemption mechanism
status: Done
assignee: []
created_date: '2026-08-03 08:42'
updated_date: '2026-08-03 12:25'
labels: []
milestone: M5 - Supply chain and repo hygiene
dependencies: []
priority: high
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Found while writing CONTRIBUTING.md under TASK-24.

.github/workflows/ci.yml greps every Markdown file for U+2014 and fails the build on any hit. The rule itself is wanted and should stay. The problem is that it has no exemption, so no document in the repository can quote the character even to explain the rule that bans it. CONTRIBUTING.md currently has to refer to it by code point and explain the workaround, which is exactly the kind of contortion that signals a missing escape hatch.

This will bite again the moment anyone documents the convention with a before-and-after example, which a public-facing CONTRIBUTING or style guide naturally wants.

Options, in rough preference order: allow an inline opt-out marker on a line (a trailing comment or an HTML comment) that the grep skips; allow a per-file allowlist in the workflow; or scope the check to exclude fenced code blocks, since a quoted example would normally sit in one. The last is the most useful but the hardest to do with grep alone, and this repository's own standard is that a deliberately dumb check that fails loudly beats a clever one that silently misses cases, so do not over-engineer it.

Whatever is chosen, the check must still catch a stray em-dash in ordinary prose, which is the case it exists for. Prove that with a test.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 A document can quote U+2014 for legitimate documentation purposes without failing CI
- [ ] #2 A stray em-dash in ordinary prose still fails CI, proven by a test
- [ ] #3 The exemption mechanism is documented in CONTRIBUTING.md
- [ ] #4 CONTRIBUTING.md's code-point workaround is replaced by a direct quotation if the chosen mechanism allows it
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [ ] #1 Run /simplify on the changed code and apply the cleanups it surfaces
- [ ] #2 Run /code-review at high effort on the final diff and resolve every finding
<!-- DOD:END -->

## Final Summary
Landed in commit 671e678. check-em-dash.sh accepts a per-line HTML-comment exemption marker (named in tests/cases/checks-em-dash-exemption.sh); a marker that exempts nothing is itself an error. Covered by that same case.
