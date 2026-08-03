# Maven CI Playbook

A field-tested playbook for CI optimization of Maven projects, distilled from months
of real experiments on [Apicurio Registry](https://github.com/Apicurio/apicurio-registry),
an open-source API and schema registry built on Maven and Quarkus.

## The thesis

**Assess before you optimize.** Most CI optimization techniques' value on a given
project is decided by measurable structural properties of that project (per-module
test-file distribution, module dependency closure shape, PR mix, job timing
variance), not by how clever the technique is or how well it worked somewhere else.
A negative result backed by real measurements is worth more than a positive result
backed by vibes -- and a technique that looks good in a blog post or a competitor's
CI can still be structurally disqualified for your repo before you write a line of
integration code.

This playbook is built around four measurements (`playbook/01-assess-first.md`) that
answer, with numbers, whether a given technique's *ceiling* is worth chasing on your
project at all. It exists because Apicurio Registry ran that exact process on
semantic affected-module detection (Scalpel), spent real engineering time
integrating and shadow-testing it, and then retired it -- not because the tool was
broken, but because the project's structure (a dominant hub module, a narrow
independent-module PR share) capped its value near zero. That result, with its
supporting measurements, is documented in full in
`case-studies/scalpel-affected-modules.md`. It's the origin story for this whole
playbook.

## Quickstart

Clone to a first real measurement on your own repo, in about a minute.

**Prerequisites.** The first command needs nothing but `bash` and the usual POSIX
tools (`find`, `awk`, `sort`), so `bash --version` is the only check it requires. The
other three tools reach GitHub through the `gh` CLI, which means `gh auth status`
must report a logged-in account; the two of those that do their arithmetic in Python
(`assess-job-timings.sh` and `assess-experiment-accuracy.sh`) also need `python3
--version` to answer. Measurement 2 has no tool at all, being a `mvn dependency:tree`
walk you run yourself, so it wants `mvn -v` too.

**Run the one measurement that gates the rest.** `assess-test-weight.sh` takes no
credentials, no config file and no network, and it returns in well under a second.
Point it at any Maven reactor root, meaning the directory holding the aggregator
`pom.xml`:

```
$ git clone https://github.com/paoloantinori/maven-ci-playbook.git
$ cd maven-ci-playbook
$ ./tools/assess-test-weight.sh ~/src/your-maven-repo
```

Here it is run against a checkout of Apicurio Registry, the repo this playbook came
from, at `~/src/apicurio-registry`. It prints 20 module rows; the top four and the
last are kept below, the rest elided:

```
Module test-file distribution for: /home/pantinor/src/apicurio-registry
Total test files: 625

MODULE                            FILES    SHARE
------------------------------------------------------------
app                                 304    48.6%
integration-tests                   101    16.2%
schema-util                          58     9.3%
operator                             54     8.6%
...
config-index                          0     0.0%

=== Hub detection (threshold: 40%) ===
HUB: app holds 48.6% of test files (> 40% threshold).
  Module-level affected-module detection has a low ceiling: any PR that
  touches app's dependency closure still runs most of the reactor's tests.
```

**How to read it.** SHARE is each top-level module's percentage of the reactor's
total test files, so the top row tells you how concentrated your test mass is; the
`<root>` row, when present, is the reactor root's own `src/test` and nothing below
it. The Hub detection section lists every module over the threshold (default 40%,
change it with `--hub-threshold PCT`) and is simply empty when no module clears it,
which is the no-hub answer rather than a failure.

**What to do next.** If a hub was found, module-level test-skipping (Scalpel,
GIB-style tools, path filters mapped 1:1 to modules) is capped before you evaluate
any of them, because PRs touching the hub's closure still run its tests: read
`case-studies/scalpel-affected-modules.md`, which is that verdict followed all the
way to a retirement, and spend the effort on sharding the hub's own suite instead
(`playbook/02-techniques.md`). If no hub was found, that ceiling is still open, so
continue with Measurements 2 and 3 in `playbook/01-assess-first.md`: how much of the
reactor sits inside your largest module's dependency closure, and how many of your
real merged PRs land outside it (`tools/assess-pr-mix.sh`, the first tool here that
needs `gh` and a config file copied from your own CI path filters).

## How to use this

1. **Start with `playbook/01-assess-first.md`.** Run the assessment tools in `tools/`
   against your own repo before reading any further. The four measurements it walks
   through will disqualify most techniques immediately and narrow the rest to a
   short, evidence-backed shortlist.
2. **Check `playbook/02-techniques.md`** for the technique(s) your measurements
   didn't disqualify. Every entry lists applicability conditions -- when a technique
   pays off, what structurally disqualifies it, and measured evidence where it
   exists (including techniques Apicurio tried and rejected, with the numbers that
   killed them).
3. **If a technique survives assessment, run it as an honest experiment**, per
   `playbook/03-experiments.md`: shadow mode against a control group, accuracy
   before timing, a defined noise floor, and kill criteria decided in advance.
   `tools/assess-experiment-accuracy.sh` does the accuracy half of that comparison
   from run history you already have, with no extra CI compute.
4. **Read the case studies** (`case-studies/`) for the full arc of two real
   evaluations, including the parts that didn't work: the Scalpel affected-module
   retirement, and a three-act dependency-usage-analysis investigation on a Quarkus
   reactor (`maven-dependency-plugin:analyze`, then DepClean, then a purpose-built
   Quarkus-aware analyzer -- each with its own documented blind spots).
5. **Use `skills/ci-assessment/`** if you're running this playbook's method inside
   an AI coding agent (Claude Code or similar): it's a packaged workflow that runs
   the assessment tools, interprets the results per `01-assess-first.md`, and
   produces a recommendation report with an explicit DISQUALIFIED/WORTH-AN-
   EXPERIMENT/ADOPT-DIRECTLY verdict per technique.

## Structure

```
playbook/
  01-assess-first.md      The four measurements: why, how, what decision each drives
  02-techniques.md        Technique catalog with applicability conditions
  03-experiments.md       How to run an honest CI experiment
case-studies/
  scalpel-affected-modules.md      Full arc: hypothesis -> shadow group -> retirement
  dependency-analysis-quarkus.md   Three tools, three sets of blind spots
  no-hub-debezium.md               A reactor with no hub: the opposite column
tools/
  assess-test-weight.sh    Per-module test-file distribution, hub detection
  assess-pr-mix.sh         PR classification against your repo's real path filters
  assess-job-timings.sh    Per-job CI timing, single-run and multi-run-with-variance
  assess-experiment-accuracy.sh  Control-vs-shadow job agreement from run history
  pr-mix-config.example.conf   Example config (Apicurio's real path filters)
skills/
  ci-assessment/           Claude Code skill: run the method, produce a report
backlog/                   Task tracking (Backlog.md), definition-of-done wired to
                            /simplify + /code-review
.github/workflows/ci.yml   Lint gate: bash -n, shellcheck, no-em-dash check on docs
SECURITY.md                What the tools access, threat model, how to report
```

## Security and permissions

This repository asks you to run shell scripts against your own repository with
your own `gh` credentials, so here is what they do, in short. `SECURITY.md` has
the long version, including the commands that reproduce every claim below rather
than asking you to take it on trust.

**What they read.** Three of the tools call `gh`, and between them they issue
exactly four commands: `gh pr list` and `gh pr diff --name-only`
(`assess-pr-mix.sh`), and `gh run list` and `gh run view --json jobs`
(`assess-job-timings.sh` and `assess-experiment-accuracy.sh`, both through
`tools/lib/gh-runs.sh`). That is merged PR numbers, titles and changed-file
paths, plus workflow run and job metadata. There is no `gh api` call anywhere.
`assess-test-weight.sh` is a `find` over a local checkout and needs no
credentials at all; `assess-dependency-closure.sh` drives Maven and likewise
never calls `gh`.

**What they need.** Read access to the pull requests and the Actions run history
of the repository you point them at, which on a fine-grained token is the
"Pull requests" and "Actions" permissions at read level. Note that a classic
token has no read-only equivalent for a private repository: `repo` grants write
as well, so the credential `gh` already holds is probably broader than these
tools use. The tools never read, print or store a token; authentication is
entirely `gh`'s.

**What they never do.** No `gh` command in any tool writes to GitHub. No tool
contains `curl`, `wget` or any other outbound client, and nothing is sent
anywhere. Scratch space comes from `mktemp` and is removed in an `EXIT` trap,
including on error paths. The one exception is `assess-dependency-closure.sh`,
which runs `mvn validate` and `mvn dependency:tree` in your checkout: Maven
resolves artifacts into your local repository (`~/.m2/repository` by default),
so that tool does write there. It asks for nothing past `validate`, which on a
plain reactor leaves the checkout itself untouched, though what `validate` runs
is the measured project's business and not something this tool controls.

**The `assess-pr-mix.sh` config file is input, not code.** It is parsed as
`KEY=VALUE` lines against an allowlist of three keys, with values taken
literally and any unrecognised key rejected. It used to be loaded with `source`,
which executed it as bash with your privileges. A config someone hands you can
now give you wrong numbers, which is bad enough, but it cannot run commands.

**Threat model.** These are assessment tools for a human to run against a
repository they already have access to, and to read the output of themselves.
They are not CI gates and are not built to be handed untrusted input: arguments
and the config file are trusted as far as the person typing them is. Note also
that running `assess-dependency-closure.sh` against a repository means running
that repository's Maven build configuration, which is inherent to measuring a
reactor and not something the tool can defend against.

## Origin

Everything in this playbook is sourced from real measurements taken on Apicurio
Registry's CI, mostly documented in two GitHub Discussions on that repository:

- [Discussion #8364 -- CI Build Optimization: Timing Baselines and Measured Impact](https://github.com/Apicurio/apicurio-registry/discussions/8364):
  the actual before/after timing data (total shard time 59m55s down to 43m59s across
  three waves of optimizations, then a regression back up to 91m05s from a cache-key
  pollution bug, then the Scalpel shadow-group evaluation and retirement), plus a
  running "Tried & Rejected" list with evidence for each rejected technique.
- [Discussion #8365 -- Maven CI Optimization Techniques: Cross-Project Comparison (44 OSS Projects)](https://github.com/Apicurio/apicurio-registry/discussions/8365):
  a survey of CI techniques across 44 major open-source Java/Maven/Gradle projects
  (Quarkus, Debezium, Keycloak, Apache Camel, Flink, Kafka, and others), verified
  against each project's actual repository source, plus a "Known Issues & FAQ"
  section of Maven CI pitfalls documented from Apicurio's own incidents.

Also drawn on: Apicurio Registry issues #9134-#9136 (dependency-usage analysis
findings), the `research_depclean_vs_mdp_20260801.md` and
`research_quarkus-aware-dependency-analysis_20260801.md` research notes, and
[quarkus-extension-analyzer](https://github.com/paoloantinori/quarkus-extension-analyzer),
a purpose-built Quarkus-aware dependency analyzer whose validation numbers
(`docs/M2-VALIDATION.md`) anchor `case-studies/dependency-analysis-quarkus.md`.

This is a v1 extraction of that research into a standalone, reusable playbook. Where
a claim in this repository is an inference rather than a direct measurement, it's
labeled as such in the source document.

## License

Apache License 2.0. See `LICENSE`.
