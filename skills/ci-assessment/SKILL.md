---
name: ci-assessment
description: Run a structural CI-optimization assessment against a Maven repository
  before recommending or adopting any CI speed/affected-module technique. Use when
  the user asks whether a Maven project should adopt Scalpel/GIB-style affected-module
  detection, forkCount tuning, cache splitting, a Maven Central mirror, or any other
  CI optimization technique; asks to "assess CI" or "profile CI" for a Maven repo;
  or asks why CI is slow and wants a data-driven recommendation rather than a guess.
---

# CI Assessment

A staged pipeline, modeled on this ecosystem's high-effort PR code-review command
(cheap eligibility gate -> context agent -> parallel independent findings agents ->
synthesis -> cheap per-verdict confidence scoring -> strict output contract). The
same shape works here because the underlying problem is the same: several
independent lines of evidence need to be gathered without contaminating each other,
then reconciled, then only the well-supported conclusions should reach the user.

**The thesis this pipeline enforces:** a technique's value is decided by measured
structural properties of the target repo (`playbook/01-assess-first.md`), not by the
technique's reputation, not by what this playbook's own Apicurio Registry worked
examples say, and not by a single agent's unverified impression. Every verdict this
skill produces must trace to a captured command output from Step 3, scored for
confidence in Step 5, or it does not appear in the recommendations section at all.

## Step 0: create the stage todo list

Before touching the target repo, write a todo list with one item per stage below
(Step 1 eligibility, Step 2 context, Step 3 four measurement agents, Step 4
synthesis, Step 5 confidence scoring, Step 6 report assembly). This mirrors the
source command's "make a todo list first" instruction and keeps a six-stage,
multi-agent pipeline from silently dropping a stage under context pressure.

## Step 1: eligibility check (one cheap agent)

Dispatch a single low-cost agent (haiku-tier or equivalent) to check, and nothing
more:

1. Does the target have a root `pom.xml` (is it a Maven reactor at all, and is it
   actually multi-module -- i.e. does the root `pom.xml` declare `<modules>`)?
2. Is `gh` authenticated (`gh auth status`) against the target's host, so the PR-mix
   and job-timing tools can run?
3. Does a CI config exist for the target (a `.github/workflows/` directory, or
   equivalent, with at least one path-filter-driven or module-driven workflow)?

If any check fails, **stop here** with a clear one-line message naming which check
failed and why the rest of the pipeline can't run without it (a single-module repo
has no affected-module ceiling to measure; an unauthenticated `gh` can't sample PRs
or timings; a repo with no CI config has no path filters for Measurement 3 to be
derived from). Do not proceed to Step 2 on a partial pass -- a Measurement 3 run
against invented path patterns is worse than no Measurement 3 at all (see the
false-positive guidance below).

## Step 2: context agent

Dispatch one agent to inventory the target repo's CI setup and return the facts the
four measurement agents in Step 3 need. This agent reads, it does not measure or
judge:

- The CI workflow file(s) that gate PR merges, and their `dorny/paths-filter` (or
  equivalent) path-filter blocks verbatim -- these become the basis for
  Measurement 3's config, not a generic guess.
- The unit-test job/shard structure: how many shards, what `-pl`/`-am` invocation
  each uses (this determines whether a shard command already pulls in a module's
  full dependency tree regardless of what any affected-module tool reports -- see
  `playbook/02-techniques.md`'s note on Scalpel's `-pl app -am` finding).
- The main CI workflow's name (for Step 3's job-timings agent) and repo identifier
  (`owner/name`, for the PR-mix and job-timings tools).
- Whether the target already has any existing affected-module tooling, cache
  strategy, or documented "tried and rejected" list -- if so, note it for the
  synthesis agent rather than re-discovering it from scratch.

Return these as structured facts (file paths, verbatim regex blocks, job names, shard
counts) -- not a narrative summary. Step 3's agents consume this directly.

## Step 3: four parallel measurement agents

Dispatch all four in a single message so they run concurrently and cannot see each
other's output -- independence here is load-bearing, the same way the source
command's 5 parallel review agents each work from the diff alone. Each agent must
return its actual command output as evidence, not a paraphrase of what it expects
the output to say.

**Agent A -- test-weight and hub detection:**
```bash
./tools/assess-test-weight.sh <target-repo-root> --sensitivity
```
Return the full table, the flagged hub (if any) and its percentage, the total
test-file count, and the whole threshold-sensitivity ladder. If the tool's
category-detection undercounts or drops a directory silently (a directory with
member `pom.xml` files nested more than one level down, or any `set -o pipefail`
interaction with a piped `grep -q` inside the tool -- see
`playbook/01-assess-first.md`'s tooling note on exactly this class of bug), flag it;
don't silently trust a total that looks suspiciously round or a module list that's
missing an expected category.

Two things about the hub flag that this agent must report rather than resolve.
First, **the 40% threshold is a heuristic with no derivation behind it.** Nine
public reactors measured on 2026-08-03 found no distributional break at 40 (see
`playbook/01-assess-first.md`, "Where the 40% default comes from"). If the flagged
set changes anywhere across the `--sensitivity` ladder, say so explicitly and
report the raw share as the finding ("the largest row holds X%") instead of
reporting "hub" as a fact about the repo. Second, **a flagged row may be a rolled-up
category directory rather than a module.** Check whether the flagged directory has
its own `pom.xml` and how many `pom.xml` files sit beneath it; a row covering
hundreds of sibling modules (Camel's `components`, Quarkus's `extensions`) is not a
hub in Measurement 1's sense and points the opposite way. Report which of the two
it is.

**Agent B -- dependency closure shape:**
```bash
./tools/assess-dependency-closure.sh <target-repo-root> [--hub <module>] [--profile <spec>] [--emit-config <file>]
```
This is Measurement 2's tool (per `playbook/01-assess-first.md`). `--hub` defaults
to whatever `assess-test-weight.sh` flagged in Agent A, so the two measurements
chain without a human copying a module name between them; pass `--hub` only to
override. The tool runs `mvn dependency:tree` at test scope and at compile scope,
parses both, and returns exactly the four-way split the manual walk used to
approximate: (1) direct `compile`-scope closure members, (2) direct `test`-scope
closure members, (3) transitive-only members with their hop counts, (4) anything a
build profile adds (pass `--profile`, e.g. `--profile -Dfull`). It also cross-checks
its module count against Maven's own `[n/N]` Reactor Build Order counter and
refuses (exit 1) rather than publishing a partial closure when the reactor does not
build. A committed tool with a refusal path is stronger evidence than a manual walk,
so treat its output as instrument output, not as a guess to second-guess.

Keep the manual `mvn dependency:tree -Dscope=test -pl <hub-module> -am` as the
documented fallback for the one case the tool cannot handle: a reactor that does
not build at all, where the tool refuses and the manual walk is the only way to get
a (clearly-labelled, lower-confidence) number.

**Agent C -- PR mix:**
Using Step 2's verbatim path-filter patterns (not the example Apicurio config, not
invented defaults) and the config Agent B's `--emit-config` produced:
```bash
./tools/assess-pr-mix.sh --repo <owner/name> --config <emit-config-output> --since <2-4 weeks back> --limit 30-40
```
Have Agent B pass `--emit-config <file>` so the config's `HUB_CLOSURE_PATTERNS` is
generated from the measured closure, not hand-transcribed out of the report. That
transcription step is what produced `tools/pr-mix-config.example.conf`'s wrong
pattern (an over-broad prefix that inflated the beneficiary ceiling), so do not
reproduce it by hand here: `--emit-config` exists to remove it. Do not copy
`pr-mix-config.example.conf` verbatim either; that file is Apicurio Registry's own
derived answer, not a template of path names to reuse.
Return the full classification table and the `BENEFICIARY` percentage specifically,
since that's the number Step 4 needs.

**Agent D -- job timing variance:**
```bash
./tools/assess-job-timings.sh --repo <owner/name> --workflow <main CI workflow name> --runs 15
```
Return the full mean/min/max/stddev table. Flag any job whose stddev is a large
fraction of its mean (unsafe to judge from few runs) versus any job that's stable
enough that a 2-3 run comparison would be meaningful.

## Step 4: synthesis agent

Dispatch one agent with all four measurement agents' structured output (not a
summary of it -- the actual tables and numbers) plus `playbook/02-techniques.md`.
For each technique in the catalog that's relevant given what Steps 2-3 found (don't
force a verdict on a technique with no bearing on this repo's structure), produce a
candidate verdict:

- **DISQUALIFIED** -- name the specific measurement (A/B/C/D) and the specific
  number that disqualifies it. "Hub-dominated" is not a reason; "Agent A found `app`
  holds 61% of test files against a 40% hub threshold" is. A hub flag alone is
  never enough to disqualify: the 40% line is an undated heuristic that nine
  measured reactors did not support, so a DISQUALIFIED verdict resting on
  Measurement A needs Agent B's closure or Agent C's beneficiary share behind it,
  and a hub flag that moves across Agent A's sensitivity ladder is not a
  disqualifying finding at all.
- **ADOPT** -- for techniques `playbook/02-techniques.md` documents as structurally
  insensitive (plugin skips, path-filter-based job gating) with no disqualifying
  finding from Steps 2-3.
- **NEEDS-MEASUREMENT** -- the four measurements don't disqualify it outright but
  don't fully qualify it either (e.g. Measurement C's sample was small, or
  Measurement B found a narrow closure but Measurement C's beneficiary share is
  ambiguous). Point to `playbook/03-experiments.md` for how to run the actual
  experiment rather than guessing further.

Every verdict must cite which agent(s) and which specific number it rests on. A
verdict with no citation does not proceed to Step 5.

## Step 5: per-verdict confidence scoring (one cheap agent per verdict)

For each candidate verdict from Step 4, dispatch a low-cost agent with the verdict,
its cited evidence, and the four measurement agents' raw output. Score confidence
0-100 using this rubric, given to the scoring agent **verbatim**:

- **0**: Not confident at all. Contradicted by a measurement, or unverifiable from
  the captured evidence. Also 0 if the verdict rests on hearsay about the technique
  (how it performed on a different project) rather than a measurement taken in
  Step 3.
- **25**: Plausible but unmeasured. The verdict is a reasonable inference but no
  Step 3 agent's output directly supports it -- it would need a measurement that
  wasn't taken.
- **50**: Supported by a single measurement. One of Agents A-D's output directly
  supports the verdict, but no second, independent measurement corroborates it.
- **75**: Supported by multiple independent measurements, including at least one
  variance-aware timing comparison (not a single-run timing claim) if timing is part
  of the verdict's basis.
- **100**: Directly evidenced and reproducible from the captured command outputs.
  Every number in the verdict traces to a Step 3 agent's actual output, and the
  claim can be re-verified by re-running that agent's command.

**Filter: verdicts scoring under 80 move to the appendix** ("insufficient evidence,
measure X first") instead of the recommendations table. This threshold is
deliberately high -- one point above the source command's own 80 cutoff for PR
findings -- because a wrong CI-technique recommendation costs an implementation
effort, not just a wasted review comment.

## Step 6: strict output contract

Produce the report in exactly this structure. Do not add narrative sections outside
it; do not omit a section for brevity.

```
# CI Assessment: <owner/name>

## Repo Profile
- Reactor size: <default reactor module count> default, <profile> profile: <count>
- Hub module: <name> (<percentage>% of test files, stable across Agent A's
  threshold ladder | flagged only above/below <threshold>, so treat with care) |
  No dominant hub found
- Main CI workflow: <name>, gated by: <path-filter summary from Step 2>

## Four Measurements
### 1. Test-weight distribution
<Agent A's table, hub verdict, and threshold-sensitivity ladder>
### 2. Dependency closure shape
<Agent B's direct/transitive/test-scope breakdown, module counts>
### 3. PR mix
<Agent C's classification table, BENEFICIARY percentage>
### 4. Job timing variance
<Agent D's mean/min/max/stddev table, flagged high-variance jobs>

## Technique Verdicts (confidence >= 80 only)
| Technique | Verdict | Confidence | Basis |
|-----------|---------|------------|-------|
| <name>    | ADOPT / DISQUALIFIED / NEEDS-MEASUREMENT | <score> | <measurement + number> |

## Disqualified
For each DISQUALIFIED verdict: technique name, the specific measurement and number
that disqualifies it, one sentence.

## Appendix: Insufficient Evidence (confidence < 80)
For each filtered-out verdict: technique name, what was measured, what measurement
is still needed before a verdict can be trusted, and how to take it (point to the
relevant tool or to `playbook/03-experiments.md`).
```

Every number in the Repo Profile and Four Measurements sections must be the actual
output from Steps 2-3, not restated from `playbook/`'s Apicurio Registry worked
examples -- those illustrate the method on one repo at one point in time; they are
not a template to copy values from into a different repo's report (see
`playbook/01-assess-first.md`'s own tooling note on why re-deriving beats citing a
stale snapshot).

## False-positive guidance (give this to Steps 3-5's agents)

Mirrors the source command's own false-positive list, adapted to this domain:

- **A single-run timing is not evidence.** Any timing claim needs Agent D's
  multi-run mean/stddev, not a one-off "it looked faster" observation. A delta
  smaller than the stddev is noise, not a result.
- **A technique is not disqualified (or qualified) by hearsay.** "Scalpel worked for
  Quarkus" or "we tried this at my last job" is not a basis for a verdict at any
  confidence level. Only a Step 3 measurement on *this* repo counts.
- **A hub claim needs a percentage, not an impression, and a date.** "app seems big"
  is not a finding; "app holds 48.6% of test files (304 of 625) against Agent A's 40%
  threshold, measured 2026-08-03" is. The date is not decoration: the same figure read
  49.4% before a denominator bug in the tool was fixed, and a reactor's test weight
  drifts as modules are added (see `playbook/01-assess-first.md`'s tooling note).
- **The 40% threshold is not a measured constant, so a near-the-line hub is not a
  finding.** It is a heuristic starting point, and an attempt to ground it against
  nine public Maven reactors found no distributional break at 40 anywhere in the
  sample; Infinispan is flagged at 40.1% and Flink is not flagged at 37.4%, a
  difference of under three points that decides opposite verdicts (see
  `playbook/01-assess-first.md`, "Where the 40% default comes from"). If Agent A's
  `--sensitivity` ladder shows the flagged set changing, the hub verdict is the
  threshold's and not the repo's: score any verdict resting on it no higher than
  25 ("plausible but unmeasured") and report the raw share instead.
- **PR-mix needs the repo's real path filters, not defaults.** A Measurement C run
  against `tools/pr-mix-config.example.conf` unmodified, or against invented generic
  patterns, is measuring nothing about the target repo. It must use Step 2's
  verbatim filter blocks.
- **A tool's own known bugs are not the target repo's structure.** If a Step 3 tool
  produces a suspicious result (a category silently missing, a total that doesn't
  reconcile), that's a tooling finding to flag and fix, not a structural fact about
  the repo to build a verdict on. `playbook/01-assess-first.md`'s tooling note is
  the worked example of exactly this distinction.
- **Instrument provenance changes confidence, not just the number.** A closure
  produced by `tools/assess-dependency-closure.sh` (a committed tool that
  cross-checks its module count against Maven's own `[n/N]` counter and refuses
  rather than emitting a partial closure) is stronger evidence than a manual
  `mvn dependency:tree` walk, which can miss a silent truncation and carries no
  such refusal path. A Measurement B from the tool can anchor an ADOPT-or-experiment
  verdict; a Measurement B from the manual fallback (a reactor that would not build)
  is "plausible but unverified" and the report says so. Do not score the two as
  equal.
- **"Disqualified elsewhere" is not "disqualified here."** A technique this
  playbook's own case studies retired for Apicurio Registry (Scalpel) is not
  automatically disqualified for the target repo -- rerun the measurements. The
  entire premise of this skill is that structure, not precedent, decides the
  verdict.

## What this skill does not do

- It does not implement any technique. It produces a measured, confidence-scored
  recommendation; a human decides whether to act on it.
- It does not replace `playbook/03-experiments.md`'s shadow-mode process for
  NEEDS-MEASUREMENT or ADOPT verdicts on techniques that change test-skipping
  behavior -- a clean assessment is a green light to *experiment* per that page, not
  a green light to merge a blocking gate directly.
- It does not invent a Measurement B result. Agent B's closure is produced by
  `tools/assess-dependency-closure.sh`, a committed tool with a refusal path (exit
  1 when the reactor does not build, rather than a partial closure). Treat its
  output as instrument output, the same evidentiary class as Agents A/C/D. The one
  case where a manual `mvn dependency:tree` walk is the right call is a reactor
  that will not build at all, where the tool refuses: then the manual walk is the
  fallback, its output is clearly lower-confidence than a tool-produced closure,
  and the report must say so rather than presenting it as if the tool ran.
