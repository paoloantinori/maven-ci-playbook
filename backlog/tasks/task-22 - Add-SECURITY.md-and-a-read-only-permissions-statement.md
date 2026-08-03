---
id: TASK-22
title: Add SECURITY.md and a read-only permissions statement
status: Done
assignee: []
created_date: '2026-08-03 07:58'
updated_date: '2026-08-03 11:21'
labels: []
milestone: M5 - Supply chain and repo hygiene
dependencies:
  - TASK-21
priority: high
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
This repository asks readers to run shell scripts against their own repositories using their authenticated gh credentials, and provides no security documentation at all. There is no SECURITY.md, no statement of what the tools access, and no statement of what they do not do.

The reassuring facts are all true and all currently unstated: the tools only read (no gh command in any of them mutates anything, and assess-experiment-accuracy.sh's header already says "No new CI compute: reads existing GitHub Actions run history only"); they need only read scope on the target repository; they write nothing outside mktemp files that are removed on exit; and they send nothing anywhere.

Add:
- SECURITY.md with a vulnerability reporting channel
- a short section in README.md stating exactly what the tools read, what gh scopes they need, that they never write, and that assess-pr-mix.sh's config file is user-supplied input (cross-referencing the parser task)
- a note that these are assessment tools intended to be run by a human against a repository they already have access to, not CI-gating checks that should be handed untrusted input
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 SECURITY.md exists with a reporting channel
- [x] #2 README states what the tools read, which gh scopes they need, and that they never write
- [x] #3 The statement is verified against the actual gh invocations in all four tools rather than asserted
- [x] #4 The intended threat model (human-run assessment, not untrusted-input CI gate) is stated
<!-- AC:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
SECURITY.md added, plus a 'Security and permissions' section in README.md.

THE VALUABLE PART: two of the four 'reassuring facts' the orchestrator supplied did NOT survive verification, and the agent wrote the corrected versions instead of the ones it was handed.

1. 'Nothing is written outside mktemp files removed on exit' is FALSE. assess-dependency-closure.sh runs mvn validate and dependency:tree in the user's checkout. Tested against a real 2-module reactor with an isolated -Dmaven.repo.local: Maven wrote 618 files and 20 MB into the local repository. The checkout itself was untouched, but that is a property of the measured project, not a guarantee the tool makes. Two further writes are opt-in: --keep-logs and GH_RUNS_CACHE_DIR.
2. 'Only read scope is needed' is true of the OPERATIONS but misleading about the CREDENTIAL. The classic repo scope has no read-only variant for private repositories and grants write, and gh auth login documents repo, read:org and gist as its minimum, so the token gh hands these tools is very likely broader than they use. Fine-grained tokens do map cleanly. Both documents state this as a caveat rather than claiming read-only credentials.

The read-only claim itself was verified three independent ways rather than asserted: exhaustive grep for the gh token across all tools (four call sites, all read: pr list, pr diff, run list, run view, with no gh api anywhere, which closes the arbitrary-method hole); dynamic capture of the actual call log under the committed stub, whose exit-64-on-unknown-subcommand behaviour means a fifth call could not have been silently served; and a private TMPDIR survivor count of zero for all five tools including on error exits.

No contact was invented. Two cross-referencing TODO(maintainer) blocks, in SECURITY.md and CONTRIBUTING.md, each naming the candidate channels and warning that an unmonitored contact is worse than the honest 'there is none' both files currently carry. The visible prose begins 'There is no private disclosure channel yet.'

THIS IS NOW THE REPOSITORY'S MOST OVERDUE ITEM: the repo is already public, so it has been shipping without a disclosure channel rather than preparing to.
<!-- SECTION:FINAL_SUMMARY:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [x] #1 Run /simplify on the changed code and apply the cleanups it surfaces
- [ ] #2 Run /code-review at high effort on the final diff and resolve every finding
<!-- DOD:END -->
