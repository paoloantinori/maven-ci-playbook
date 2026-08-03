# Maven CI Playbook

A field-tested playbook for CI optimization of Maven projects, distilled from months
of real experiments on [Apicurio Registry](https://github.com/Apicurio/apicurio-registry),
an open-source API and schema registry built on Maven and Quarkus.

The method here is not Maven-specific and the tooling is. If you are on Gradle or
anything else, read [Scope](#scope) first: it says which of the four measurements
you can take today with what is shipped, and which two would need an instrument
nobody has written.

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

## Scope

**The method is ecosystem-neutral. The tooling is Maven.**

The four measurements are questions about a repository's structure and about its
CI history, and none of the questions is Maven-specific. Two of the five
instruments in `tools/` are: `assess-test-weight.sh` finds modules by their
`pom.xml` and counts `src/test/**`, and `assess-dependency-closure.sh` drives `mvn
validate` and `mvn dependency:tree`. Both exit on a repository with no root
`pom.xml`. The other three never look at the build at all. They read merged-PR
diffs and GitHub Actions job records through `gh`, so what produced the project is
none of their business.

| Measurement | Instrument here | On a Gradle project |
|---|---|---|
| 1. Per-module test-file distribution, hub detection | `tools/assess-test-weight.sh` | Maven-only. Needs an instrument nobody has written; sketch below. |
| 2. Hub dependency closure, test scope and profiles included | `tools/assess-dependency-closure.sh` | Maven-only. Needs an instrument nobody has written; sketch below. |
| 3. PR mix against your CI's real path filters | `tools/assess-pr-mix.sh` | Runs unchanged, but one of its three inputs comes from Measurement 2. |
| 4. Per-job timing baseline and variance | `tools/assess-job-timings.sh` | Runs unchanged. |

**What a Gradle user can run today, unchanged.** Measurement 4, completely:
`assess-job-timings.sh` asks for a repository, a workflow name and either a run id
or a sample size, and not one of those says anything about the build.
`assess-experiment-accuracy.sh`, which is the experiment-stage tool rather than one
of the four, wants the same plus the two job-name patterns it compares, and is
equally indifferent. Measurement 3's tool also runs unchanged, because it
classifies changed-file paths against three `grep -E` pattern sets and never
consults a build file. Two of those three sets, `JAVA_PATTERNS` and
`CI_PATTERNS`, are copied out of your CI workflow either way. The third,
`HUB_CLOSURE_PATTERNS`, is Measurement 2's output, so on a Gradle reactor you
supply it by hand from a closure you measured yourself, and the closure tool's
`--emit-config` shortcut is not available to you. Measurements 1 and 2 are the
ones you cannot take with what is shipped here.

**What would take them.** Neither is a rewrite, and both are recorded here so the
gap is a decision rather than an omission:

- *Measurement 1* is the same counting rule with a different marker for "this
  directory is a module": `build.gradle` or `build.gradle.kts` instead of
  `pom.xml`, or the `include` lines in `settings.gradle[.kts]`. Gradle's Java
  plugin puts test sources at `src/test/java` by the same convention Maven does,
  so the counting side transfers as it stands.
- *Measurement 2* has no single command as close as `mvn dependency:tree
  -Dscope=test`. The nearest analogue is `./gradlew -q :<hub>:dependencies
  --configuration testRuntimeClasspath` (and `testCompileClasspath` for the
  compile-side read), where sibling subprojects appear as `project :name` rather
  than as `group:artifact:version` coordinates, which is the reactor-member
  versus third-party distinction this measurement is built on.
  `./gradlew -q projects` gives the denominator. The awkward part is not the
  command, it is that Gradle's configuration model has no single thing playing
  the role Maven's `test` scope plays, so you have to decide which configuration
  is the one your CI actually resolves before the closure means anything.

Those commands were checked against Gradle's current user guide, and nothing
here has been run against a real Gradle reactor by anyone. Treat the sketch as a
starting point, not as a measured recipe. That is also why no Gradle instrument
is shipped: an unvalidated tool that prints a confident share is the exact
failure mode this repository exists to argue against, and there is no Gradle
evidence set here to validate one against. A port with its own measurements
behind it is welcome, per `CONTRIBUTING.md`.

**The prose reaches wider than the tools, on purpose.** The technique catalog's
survey population is 44 Java/Maven/Gradle projects, and some of what it catalogs
is a property of GitHub Actions rather than of Maven: the cache-key pollution
pitfall bites any `hashFiles` glob paired with `download-artifact`, whatever the
glob matches. `playbook/02-techniques.md` says per entry which side of that line
it sits on. Every measured number in it was taken on a Maven project, which is a
limit on the evidence, not a limit on the question.

## Quickstart

Clone to a first real measurement on your own repo, in about a minute.

**Prerequisites.** The first command needs nothing but `bash` and the usual POSIX
tools (`find`, `awk`, `sort`), so `bash --version` is the only check it requires. Of
the other four tools, three reach GitHub through the `gh` CLI (`assess-pr-mix.sh`,
`assess-job-timings.sh`, `assess-experiment-accuracy.sh`), which means `gh auth
status` must report a logged-in account. The fourth, `assess-dependency-closure.sh`,
drives Maven in your checkout instead, so it wants `mvn -v` to answer (or the
reactor's own `mvnw`, which it prefers when it finds one). Three of the five do
their arithmetic in Python and need `python3 --version`: the two `gh` tools that
compute statistics, and the closure tool.

**Run the one measurement that gates the rest.** `assess-test-weight.sh` takes no
credentials, no config file and no network, and it returns in seconds: 1.6s on this
machine against a synthetic 20-module reactor holding 621 test files, which is the
shape of the Apicurio Registry run shown below. Point it at any Maven reactor root,
meaning the directory holding the aggregator `pom.xml`:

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
(`playbook/02-techniques.md`). Measurement 2 then prices the cap:
`tools/assess-dependency-closure.sh <repo-root>` defaults its hub to whatever this
run flagged, so the two chain without a module name being copied between them.

If no hub was found, that ceiling is still open, so continue with Measurements 2
and 3 in `playbook/01-assess-first.md`: how much of the reactor sits inside your
largest module's dependency closure (the same tool, this time with `--hub MODULE`,
because with nothing flagged it has no hub to default to and refuses to guess one),
and how many of your real merged PRs land outside it (`tools/assess-pr-mix.sh`, the
first tool here that needs `gh` and a config file). `--emit-config FILE` on the
closure tool writes the `HUB_CLOSURE_PATTERNS` half of that config straight out of
the closure it just measured; the path-filter half you copy from your own CI.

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
   produces a recommendation report carrying an explicit ADOPT, DISQUALIFIED or
   NEEDS-MEASUREMENT verdict per technique. Each verdict has to cite the
   measurement and the number it rests on, and is scored for confidence
   separately; anything under 80 lands in an appendix saying what is still
   unmeasured rather than in the recommendations.

## Structure

```
playbook/
  01-assess-first.md      The four measurements: why, how, what decision each drives
  02-techniques.md        Technique catalog with applicability conditions
  03-experiments.md       How to run an honest CI experiment
case-studies/
  scalpel-affected-modules.md      Full arc: hypothesis -> shadow group -> retirement
  dependency-analysis-quarkus.md   Three tools, three sets of blind spots
tools/                     Five tools: two read a Maven checkout, three read
                            GitHub through gh. See "Scope" above.
  assess-test-weight.sh          M1: per-module test files, hub detection
  assess-dependency-closure.sh   M2: hub closure, and the pr-mix config
  assess-pr-mix.sh               M3: PR mix vs. your real CI path filters
  assess-job-timings.sh          M4: per-job timing, single-run and N-run
  assess-experiment-accuracy.sh  Control-vs-shadow agreement, run history
  lib/gh-runs.sh                 Shared gh run-scan loop (M4 + accuracy)
  pr-mix-config.example.conf     Example config (Apicurio's real filters)
tests/                     Fixture-and-stub regression suite: ./tests/run-tests.sh,
                            no credentials, no network, every gh call served from
                            a committed fixture
skills/
  ci-assessment/           Claude Code skill: run the method, produce a report
backlog/                   Task tracking (Backlog.md), definition-of-done wired to
                            /simplify + /code-review
.github/workflows/ci.yml   Two jobs: the lint gate (bash -n, shellcheck, no-em-dash
                            over docs) and the regression suite
.github/dependabot.yml     Monthly bump for the SHA-pinned action in that workflow
.shellcheckrc              source-path=SCRIPTDIR, so a local shellcheck agrees
                            with CI
CONTRIBUTING.md            The evidentiary standard, prose conventions, CI, backlog
CHANGELOG.md               Notable changes, corrections to published figures first
SECURITY.md                What the tools access, threat model, how to report
LICENSE                    Apache License 2.0
```

## Security and permissions

This repository asks you to run shell scripts against your own repository with
your own `gh` credentials, so here is what they do, in short. `SECURITY.md` has
the long version, including the commands that reproduce every claim below rather
than asking you to take it on trust.

**What they read.** Three of the five tools call `gh`, and between them they issue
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
