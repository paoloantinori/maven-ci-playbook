---
id: TASK-38
title: skills/ci-assessment/SKILL.md still tells agents Measurement 2 has no tool
milestone: M3 - Close the Measurement 2 gap
status: Done
assignee: []
created_date: '2026-08-03 12:46'
labels: []
dependencies: []
priority: high
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
tools/assess-dependency-closure.sh landed this cycle and closed the Measurement 2 gap. The assessment skill has not been told, and it is now the last artifact in the repository still asserting the gap exists.

Two sites, both verified:
- Line 115 hands Agent B a raw 'mvn dependency:tree -Dscope=test -pl <hub-module> -am' to run by hand.
- Line 297 says 'Agent B's dependency:tree walk is manual-but-guided, not a canned tool -- treat its output with the same evidentiary weight as Agents A/C/D's tool output, not less, but do not pretend a tool ran it.'

That last sentence was carefully written and is now exactly backwards: an agent following it will hand-derive a closure and be told NOT to pretend a tool ran, when a tool exists, is committed, and produces better output than the manual walk (direct compile-scope, direct test-scope and transitive-only members separated with hop counts, reactor counts cross-checked against Maven's own [n/N] counter, and a refusal rather than a partial closure when the reactor does not build).

The consequence is not cosmetic. Step 3's Agent C builds HUB_CLOSURE_PATTERNS from Agent B's findings, and hand transcription at exactly that step is what produced the shipped example config's wrong pattern, which inflated the beneficiary ceiling. --emit-config exists to remove that step. A skill that routes agents around it reintroduces the defect the tool was built to prevent.

Update Agent B's instructions to invoke the tool, keep the manual dependency:tree as the documented fallback for when the reactor will not build, and rewrite the 'what this skill does not do' bullet. Also check whether Step 4's verdict rubric and Step 5's confidence scoring should treat a tool-produced closure differently from a hand-derived one; a measurement taken by a committed tool with a refusal path is stronger evidence than a manual walk, and the rubric currently cannot express that.

While in the file, check every other tool reference for the same staleness. README carried five drifted claims of exactly this kind, so the base rate is high. In particular verify the tool list, any stated flags, and that the skill's account of what each tool outputs matches what the tools now actually print.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Agent B invokes assess-dependency-closure.sh, with the manual walk kept as a documented fallback
- [ ] #2 The 'not a canned tool' statement is corrected
- [ ] #3 Agent C is pointed at --emit-config rather than hand-transcribing HUB_CLOSURE_PATTERNS
- [ ] #4 Every other tool reference in the skill is checked against what the tools now do
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [ ] #1 Run /simplify on the changed code and apply the cleanups it surfaces
- [ ] #2 Run /code-review at high effort on the final diff and resolve every finding
<!-- DOD:END -->

## Final Summary
Landed in SKILL.md. Agents B and C now drive assess-dependency-closure.sh and its --emit-config; the backwards "not a canned tool" claim is corrected; a confidence rule distinguishes tool-produced from manual closures.
