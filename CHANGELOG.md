# Changelog

Notable changes to this repository.

What this repository publishes is measurements, so the entry type that carries
the most weight here is **Corrected**: a published figure that moved, with the
old value, the new value, and the defect that produced it. Two of the entries
below are corrections of already-published figures, and a reader who copied a
number out of these documents needs one place to find out that it moved.

Conventions:

- Entries land in the same commit as the change they describe.
- A **Corrected** entry names the old figure, the new figure, and the defect,
  and points at the document that carries the full correction note. The note in
  the document stays the authoritative account; this file is the index into it.
- Headings are dates in ISO 8601 order, not version numbers. No release has been
  tagged. The README describes the current state as "a v1 extraction", but there
  is no corresponding git tag, so nothing here claims one. If releases are ever
  tagged, headings become `## [x.y.z] - YYYY-MM-DD`.
- Otherwise this follows the [Keep a Changelog][kac] format, with **Corrected**
  added to its section types.

[kac]: https://keepachangelog.com/en/1.1.0/

## Unreleased

### Added

- `tests/run-tests.sh`, a dependency-free regression suite. 15 cases, one per
  defect fixed in this cycle, each asserting on output content rather than exit
  status alone and each demonstrated to FAIL against the pre-fix implementation
  via a `TOOLS_DIR` override. Against tree `0c7231c^` the only golden that fails
  is `root-tests`, while `target-noise`, `odd-names` and `kotlin` pass, which is
  the evidence that those three lock in already-correct behaviour rather than
  guarding a fix.
- A `Tool regression tests` job in CI, running on every push and pull request.
  It needs no credentials or network: every `gh` call is served from committed
  fixtures, so it is safe on a fork pull request.
- `.shellcheckrc`, so a local ShellCheck run resolves `source=` directives the
  same way CI does.
- `tools/assess-dependency-closure.sh`, closing the one measurement in the method
  that had no tool. Measurement 2 previously required a hand-derived
  `mvn dependency:tree` walk, and its output is what Measurement 3's
  `HUB_CLOSURE_PATTERNS` is built from, so the manual step sat between two
  measurements. Reports direct compile-scope, direct test-scope and
  transitive-only members with hop counts, the default and profile-activated
  reactor sizes, and the closure as a fraction of the reactor. Defaults its hub
  to whatever `assess-test-weight.sh` flags, so Measurements 1 and 2 chain.
- `tests/`, this repository's first test infrastructure: seven synthetic Maven
  reactors with recorded goldens, a `gh` stub that replays canned responses from
  data files (applying the tools' real `--jq` filters rather than pre-rendering
  around them), and a `sleep` stub that logs requested durations, which turns a
  20-second backoff assertion into 0.15 seconds. Every previously-shipped
  silent-wrong-answer defect is now reproducible from a committed fixture.
- `tools/lib/gh-runs.sh`, the run-scanning loop that `assess-job-timings.sh` and
  `assess-experiment-accuracy.sh` had been carrying near-verbatim copies of, with
  an opt-in cache keyed by run id and projection (a completed run is immutable).
- A README quickstart: prerequisites with a verification command each, the one
  command that needs no credentials, config or network, how to read its output,
  and what to do next depending on whether a hub was found.
- `CONTRIBUTING.md`, writing down the evidentiary standard the documents already
  practice (measurements over assertions, inference labeled as inference, source
  conflicts surfaced, headline numbers recomputed from the raw population,
  published numbers corrected in place, negative results published with their
  data), with the precedent for each rule cited from the existing documents.
  Also documents the prose conventions, the backlog, and the project-wide
  definition of done from `backlog/config.yml`.
- `.github/dependabot.yml`, a `github-actions` ecosystem entry on a monthly
  schedule, so the SHA-pinned `actions/checkout` in `.github/workflows/ci.yml`
  stops aging silently. Monthly rather than weekly because this repository's
  change rate does not justify weekly pull requests.
- A root `.gitignore` covering `.remember/`, editor and OS noise, and test
  scratch directories. `.remember/` was previously untracked only because of a
  nested `.gitignore` inside the directory, which does not survive the directory
  being recreated.
- This changelog.

### Changed

- CI runs on every branch, not only `main`. A pushed feature branch previously
  produced no run at all, so commits could sit on the remote with zero CI
  evidence while every gate passed locally. The filter is `**` rather than `*`
  because `*` does not match a ref containing a slash.
- ShellCheck runs at default severity with `-x`, over a file list discovered by
  `find` across `tools/`, `tools/lib/` and `tests/`. The previous
  `-S warning tools/*.sh` silently excluded the shared library and every test
  file, and a glob cannot report the files it failed to match.
- `--runs N` now means N. Both run-scanning tools passed N to `gh run list`,
  which returns N runs of any status, and only then filtered to completed ones,
  so asking for 20 samples could silently yield 6. They now widen the listing
  window until N completed runs are in hand, and print runs listed, runs
  completed and runs sampled separately, naming the reason when short. This is
  what `playbook/01-assess-first.md` Measurement 4 already claimed.
- The CI ShellCheck step now prints `shellcheck --version` before linting.
  ShellCheck is deliberately left unpinned; the reasoning, and the conditions
  that would justify revisiting it, are recorded in `CONTRIBUTING.md` under
  "Linting and CI".

### Fixed

- Seven defects found by an independent review of the 2026-08-03 tool fixes,
  four of them able to print a confident wrong answer at exit 0:
  - A double-count regression introduced by the root-module fix itself. On a
    root carrying fixture poms under `src/test/resources`, the bare `src/`
    directory matched the category-directory branch, so the root's tests landed
    in two rows at once. A three-file fixture reported a total of five and lost
    the hub verdict entirely.
  - A failing `gh pr list` was reported as an empty window at exit 0, byte for
    byte identical to a repository that genuinely merged nothing.
  - An invalid regex in a config file made `grep` exit 2, which
    `&& echo true || echo false` folds into "false". One unbalanced parenthesis
    produced a 0% beneficiary share, the disqualifying verdict in the decision
    table, at exit 0.
  - An unreadable module directory was silently dropped from the count, leaving
    the denominator intact and every share overstated.
  - The `find` and `pipefail` interaction was still live in every counting
    pipeline. The guard added earlier covered a missing path, not an unreadable
    one, and in two pipelines the tool exited 1 having printed nothing at all.
  - A mistyped flag *name* was swallowed by the argument parser's catch-all and
    became the repository path, so `--hub-threshhold 90` printed a full verdict
    at the default threshold.
  - A comma-decimal locale flipped the hub verdict, because the percentage is
    formatted by one `awk` and re-parsed by another.

### Corrected

- The Apicurio CI timing history: **four waves -> three waves**, and both
  endpoints are **total shard time**, not wall clock. Discussion #8364 records
  four baselines (v1, then Post First, Second and Third Wave), which is three
  waves of optimization, and labels the figures "Total shard time". The
  59m55s and 43m59s values themselves are unchanged.

- `app`'s share of Apicurio Registry's test files: **49.4% -> 48.6%**, and the
  reactor total: **615 -> 625 test files**. One defect, not two.
  `tools/assess-test-weight.sh` was silently dropping the `serdes/` category (10
  test files) from its denominator, so the stale share was a correct `app` count
  of 304 over a short total. Full note in
  `case-studies/scalpel-affected-modules.md` ("Figures corrected"), with what
  the tool was getting wrong in `playbook/01-assess-first.md`'s tooling note.

## 2026-08-03

### Fixed

- Three defects in the assessment tools sharing one shape, an error path that
  returns a plausible value instead of failing:
  - `assess-test-weight.sh` counted root-module test files in neither the
    per-module rows nor the denominator, inflating every share and able to flip
    the hub verdict.
  - `assess-test-weight.sh` did not validate `--hub-threshold`; a non-numeric
    value coerced to 0 in the awk comparison and flagged every module as a hub
    at exit 0.
  - `assess-pr-mix.sh` silently dropped PRs whose `gh pr diff` failed or came
    back empty, then printed the BENEFICIARY figure (the number the playbook
    designates as the adoption ceiling) unqualified against the shrunken sample.

### Added

- 27 backlog tasks across six milestones in `backlog/tasks/`, covering the
  remaining findings from the assessment pass: test harness, the missing
  Measurement 2 tool, evidence breadth, supply chain, and adoption.

## 2026-08-02

### Added

- `tools/assess-experiment-accuracy.sh`, generalizing Apicurio's
  `scalpel-accuracy-check.sh` into a reusable control-versus-shadow job
  agreement check. It takes `--control-pattern` and `--shadow-pattern` instead
  of Scalpel's hardcoded naming, scans completed workflow runs (no new CI
  compute), and classifies each paired job as MATCH, FALSE_NEGATIVE, or NOISE.
  This closed a gap the playbook had previously documented as unfilled.

## 2026-08-01

### Corrected

- Scalpel shadow-group compute cost: **~4.5h/week -> 99.8h/week**, roughly 22x.
  The published figure had been derived from an N=2 wall-clock timing delta
  rather than from runner-minutes consumed, two different metrics because shadow
  shards run off the merge critical path. The corrected figure comes from a
  full-lifetime enumeration of all 1526 PR-triggered `Verify` runs (2026-07-15
  to 2026-08-01), which also showed the original ~84h/week estimate had been
  roughly right rather than 18x over. Full note in
  `case-studies/scalpel-affected-modules.md` under "Compute cost"; how the wrong
  figure survived a fact-check is recorded in `playbook/03-experiments.md`,
  "When your own published number fails the audit". That section was added by
  this change.

### Added

- Initial extraction of the playbook from the Apicurio Registry CI research:
  `playbook/01-assess-first.md` (the four measurements),
  `playbook/02-techniques.md` (technique catalog with applicability conditions),
  `playbook/03-experiments.md` (honest experiment method), the Scalpel and
  Quarkus dependency-analysis case studies, the first three assessment tools,
  the `ci-assessment` agent skill, and the CI lint gate.
