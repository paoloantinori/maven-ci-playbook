# Contributing

What this repository publishes is measurements and the decisions they justify:
per-module test-file distributions, PR-mix classifications, timing baselines,
and adopt-or-reject verdicts a reader is expected to act on, up to and including
retiring a tool they have already integrated. That makes the bar for a change
here evidentiary rather than stylistic. The bar is also unusual enough that it
is written down here instead of being left for you to infer from the prose.

Every rule below is already practiced somewhere in the repository, and each one
cites the precedent that shows what compliance actually looks like. Read the
precedent before you argue with the rule.

## The evidentiary standard

### 1. Measurements over assertions, and label the source

A number here carries its source, the population it was computed over, and where
applicable the date it was taken. "Faster", "most projects", and "significant"
are not claims, they are placeholders for a measurement nobody has taken yet. A
negative result backed by real measurements outranks a positive result backed by
vibes, which is the README's thesis and applies to contributions as much as to
the content.

> **Precedent:** `playbook/02-techniques.md` opens with "Numbers are labeled by
> source; inferences are labeled as such", and every technique entry names the
> discussion, PR, or command its figures came from, or says plainly that no
> measured evidence exists. `playbook/01-assess-first.md` states that its
> Apicurio figures are a worked example, "not a claim about your repo".

### 2. Inference is labeled as inference

Where you reason past the data, say so in the sentence that does it. An
unlabeled inference is indistinguishable from a measurement to every reader who
was not in your head, and it will be cited as one.

> **Precedent:** `playbook/02-techniques.md` proposes that Apicurio's `-T0.5C`
> may have been an earlier setting later bumped to `-T 1C`, and immediately
> marks it "an inference, not a confirmed timeline".
> `case-studies/dependency-analysis-quarkus.md` records that the M1 evidence
> document's prediction about the bytecode signal was flagged as unverified at
> the time it was made.

### 3. Source conflicts get surfaced, not silently resolved

When two sources disagree, publish the disagreement, say which one you would
trust and why, and leave the reader able to check. Picking the more convenient
number and saying nothing is the failure this rule exists to prevent.

> **Precedent:** `playbook/02-techniques.md`, under the parallel-build
> technique, carries a section headed "Source conflict, flagged rather than
> silently resolved": Discussion #8365's technique matrix lists Apicurio at
> `-T0.5C` while the live `.mvn/maven.config` and Discussion #8364's timing
> baseline both say `-T 1C`. Two sources internal to the same project contradict
> each other. The page reports both, recommends the live config, and tells you
> not to restate `-T0.5C` as current without re-checking it.

### 4. Recompute headline numbers from the raw population before publishing

Matching a secondary source is not verification. It proves only that two copies
of a number agree with each other, and says nothing about whether the number was
right the first time. Before a figure becomes a headline, recompute it from the
full raw population, not from a sample and not from an intermediate summary.

> **Precedent:** `playbook/03-experiments.md`, "When your own published number
> fails the audit". A "compute cost ~4.5h/week" figure was fact-checked against
> the write-up it came from, matched it, and shipped as verified. It was still
> wrong: the underlying write-up had derived it from an N=2 wall-clock timing
> delta rather than from runner-minutes consumed, two metrics that differ
> precisely because shadow jobs run off the merge critical path. A full-lifetime
> enumeration of all 1526 PR-triggered `Verify` runs, summing the job-level
> `completed_at - started_at` for every Scalpel-named job, put the real figure
> at 99.8h/week, roughly 22x the published one.

### 5. Correct published numbers in place, where they were published

A refuted number does not get to stand because the mistake is already out the
door, and it does not get quietly swapped for the right one either. Correct it
where it was published, keep a note saying what the old figure was and why it
was wrong, and propagate the correction to every document that repeated it. "The
conclusion did not change" is the usual outcome, not a reason to skip the
correction.

> **Precedent:** `case-studies/scalpel-affected-modules.md` carries a "Figures
> corrected" note in the section whose numbers changed, recording that the share
> was once published as 49.4% and the reactor total as 615 test files. The
> 4.5h/week episode above was corrected the same way, in the case study and in a
> new method section that documents how the error survived a fact-check.

### 6. One defect is one defect: finish the diagnosis before writing it up

Two wrong numbers with one cause are one defect, and saying so is part of the
correction. Working out which of the figures was actually wrong (and which was
right all along) is what tells a reader whether their own copy of the number is
safe.

> **Precedent:** the same "Figures corrected" note establishes that the stale
> 49.4% and the stale 615 were a single defect, a category silently dropped from
> the denominator, and ties them together arithmetically: 304/615 is 49.43% and
> 304/625 is 48.64%, so `app`'s own count of 304 was correct at every stage and
> only the denominator was ever wrong. The same discipline appears in
> `case-studies/scalpel-affected-modules.md`'s noise tally, where a 46%
> shard-level noise rate was not averaged and reported as diffuse instability.
> Eleven of the 56 cases were sampled and their job logs read, and 10 of the 11
> reduced to one mechanism: skipping a module's tests also skips producing its
> test-jar, so dependent modules fail at dependency resolution. Noise gets
> root-caused, not averaged.

### 7. Publish negative results, including your own wrong predictions

A technique that did not work, with the numbers that killed it, is the most
useful thing this repository can contain. The same goes for a prediction of
yours that the data refuted: preserve it next to the outcome rather than editing
it into having been right.

> **Precedent:** `case-studies/scalpel-affected-modules.md` is a full evaluation
> that ends in retirement, and it keeps the local stress tests that the tool
> passed, the misleading single-run timing table, the structural measurement
> that actually decided it (0% genuine beneficiary PRs in a 40-PR sample), and
> the upstream fix the evaluation produced along the way.
> `case-studies/dependency-analysis-quarkus.md` preserves a prediction that
> `apicurio-registry-config-index` would resolve as used, which it did not,
> recording the wrong prediction alongside the correct outcome instead of
> silently updating the earlier claim. It documents the analyzer's own blind
> spots in the same voice.

## What this means for a pull request

- **Changing a number:** state where the new one came from, over what
  population, and re-derive it rather than copying it across documents. If it
  supersedes a published figure, follow rules 5 and 6 in the document where the
  old figure lived, and check whether any other document repeated it.
- **Adding a technique to `playbook/02-techniques.md`:** it needs applicability
  conditions and structural disqualifiers, not just a description. A technique
  with no stated disqualifier is a technique nobody has assessed.
- **Adding or changing a tool in `tools/`:** the tools exist to answer a
  measurement in `playbook/01-assess-first.md`, so say which one. The failure
  mode that matters most here is an error path that returns a plausible value
  instead of failing, which is what produces a silently wrong assessment; three
  such defects have already been fixed in these scripts. Prefer failing loudly.
- **Commit messages** carry the evidence. The existing history uses Conventional
  Commits (`feat(tools):`, `fix(tools):`, `docs:`) with a body that explains
  what was wrong, and a `Verified:` line stating what was actually run. Match
  that.

## Prose conventions

- **No em-dash.** The character at Unicode code point U+2014 must not appear in
  any Markdown file, which is why this sentence names it by code point instead
  of printing it. The `No em-dash in prose` step in `.github/workflows/ci.yml`
  greps for it with no exemption for quoting, so a file that shows the character
  fails the build even when it is documenting this rule. Use ` -- ` where the
  existing documents use it, or a period, or parentheses.
- Wrap prose at roughly 80 columns, matching the existing files.
- Direct voice, no marketing register. Say what is not known when it is not
  known.
- Reference other documents by repository-relative path, in backticks, the way
  the existing files cross-reference each other.

## Linting and CI

`.github/workflows/ci.yml` runs three checks on every push to `main` and every
pull request: `bash -n` over `tools/*.sh`, ShellCheck, and the no-em-dash grep.
Run them locally before opening a pull request. The workflow requests only
`contents: read`, uses no secrets, and pins its one action to a full commit SHA.
`.github/dependabot.yml` keeps that pin current on a monthly cadence.

**ShellCheck is deliberately not version-pinned.** CI runs whatever ShellCheck
the runner image ships (0.9.0 on `ubuntu-24.04` as of image `20260720.247.2`),
so your local version almost certainly differs and `ubuntu-latest` will move to
a newer image eventually. The reasoning for leaving it unpinned:

- Every available pinning route costs more than the drift it prevents. A
  third-party ShellCheck action would add a supply-chain edge to a workflow that
  currently runs exactly one first-party action with no secrets. A downloaded
  release tarball with a checksum, or a pinned container image invoked from a
  `run:` step, would create a second version pin that Dependabot does not
  maintain, which is exactly the aging pin problem `.github/dependabot.yml`
  exists to solve.
- The failure mode is bounded and loud. A newer ShellCheck that finds something
  new turns CI red on a handful of small scripts, which is a visible nuisance,
  not a wrong published number. This repository's expensive failures are silent
  wrong answers, and lint drift is not one of them.
- The real cost of drift is attribution, not correctness, so the step prints
  `shellcheck --version` before running. When findings change, the log says
  whether the scripts changed or the linter did.

Revisit this if a runner-image upgrade ever costs real debugging time, or if the
lint gate grows strict enough that its exact ruleset becomes load-bearing. Until
then, unpinned and logged.

## The backlog and the definition of done

Work is tracked in `backlog/` as
[Backlog.md](https://github.com/MrLesk/Backlog.md) task files, one Markdown file
per task under `backlog/tasks/`, each with YAML front matter (`id`, `title`,
`status`, `milestone`, `dependencies`, `priority`) and three body sections:
Description, Acceptance Criteria, and Definition of Done. Statuses are `To Do`,
`In Progress`, and `Done`, per `backlog/config.yml`. Tasks are committed
alongside the code, so a defect found while doing something else gets filed
rather than fixed in passing; the current backlog was filed that way, from a
single assessment pass.

`backlog/config.yml` sets a project-wide `definition_of_done` that is copied
into every task and applies to every change:

1. Run `/simplify` on the changed code and apply the cleanups it surfaces.
2. Run `/code-review` at high effort on the final diff and resolve every
   finding.

Those two are Claude Code slash commands, because this repository is developed
with an AI coding agent in the loop. Without those tools the requirement is
unchanged in substance: a deliberate simplification pass over your own diff,
then an independent adversarial review of the final diff, with every finding
resolved rather than acknowledged. State in the pull request which of the two
you did and how. If a definition-of-done item cannot be completed in the same
change, file it as a task rather than dropping it, which is what `TASK-28` is.

## Scope

In scope: measurements and the tools that take them, techniques with explicit
applicability conditions, honest experiment method, and case studies including
(especially) the ones that end in a rejection. Out of scope: advice nobody
measured, and numbers whose provenance you cannot state.

## License and reporting

Contributions are accepted under the Apache License 2.0, per section 5 of
`LICENSE`. Open an issue or a pull request on the repository for defects in the
tools or in the published figures; a figure you believe is wrong is a legitimate
issue on its own, and rules 4 through 6 above say what happens next.

There is no published security contact yet. `SECURITY.md` and a read-only
permissions statement are tracked as `TASK-22` in the backlog, and until that
lands there is no private disclosure channel to point you at.

<!-- TODO(maintainer): replace the paragraph above with a pointer to SECURITY.md
     once TASK-22 lands, including the actual disclosure contact. -->
