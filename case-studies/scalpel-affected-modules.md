# Case Study: Scalpel Affected-Module Detection (Evaluated and Retired)

**Sources:** `Apicurio/apicurio-registry` Discussion #8364, comment "Scalpel Shadow
Group: Evaluated and Retired (Jul 28 - Aug 1)"; the same discussion's earlier entries
on PR #8442 (shadow-mode integration) and the "Note on #8442 -- Scalpel
Affected-Module Detection" section (local stress-testing); Discussion #8365's
"Techniques only one project does" and "Scalpel Affected-Module Detection --
Test-Scope Dependencies Limit Savings" entries.

**Lesson up front:** test-weight distribution decides an affected-module detection
tool's ceiling before the tool ever runs. Everything below is the process of
discovering that the hard way, with real measurements, and the eventual retirement
that a structural analysis (had it been run first) would have predicted.

## Hypothesis

[Scalpel](https://github.com/maveniverse/scalpel) (`eu.maveniverse.maven.scalpel`,
a Maven core extension used by Quarkus and Apache Camel) analyzes the git diff
against the POM dependency graph to skip tests on modules unaffected by a PR's
changes -- no static mapping files, fully dynamic from POM structure. Apicurio
Registry's `app` module test-shard time was the largest single share of total CI
time (`app-other` at 29% of the v4 baseline, 12m51s of 43m59s total shard time per
Discussion #8364's timing baselines). The hypothesis: since `app` dominates, and much
of the reactor's other ~40 modules presumably aren't touched by most PRs, an
affected-module tool should skip a meaningful share of those other modules' test
runs and cut total CI time.

## Local stress testing (8 scenarios, before any shadow-mode CI run)

Before spending CI compute, the team ran Scalpel locally against 8 hand-picked
scenarios (Discussion #8364, "Note on #8442"):

| Scenario | Tested | Skipped | Correct? |
|----------|--------|---------|----------|
| `.mvn/**` change | 41/41 (full build) | 0 | correct: `fullBuildTriggers` |
| `serdes/kafka/avro-serde/` only | 2/41 | 39 | correct |
| `common/` change | 30/41 | 11 | correct (`java-sdk`, `config-index` skipped) |
| `app/src/` only | 1/41 | 40 | correct: `app` is a leaf module |
| `pom.xml` comment-only | 0/41 (no-op) | 41 | correct: semantic POM analysis |
| `pom.xml` version property bump | 22/41 | 19 | correct: traces through `dependencyManagement` |
| `-Dscalpel.enabled=false` | 41/41 (disabled) | 0 | correct: override works |
| `-Dtest=` filter + Scalpel | `app` tests ran | -- | correct, but see architectural finding below |

The tool was *correct* in every scenario. This is important: Scalpel's retirement
was never about the tool being buggy. It was about the shape of the savings once you
look past "correct" to "how much."

## The architectural finding that set the real ceiling

`app` `test`-scope depends on all Kafka/NATS/Pulsar serde modules for embedded
`@QuarkusTest` round-trip tests (serialize -> register -> deserialize, seconds, no
Docker -- a deliberate, valuable testing pattern, not something to refactor away for
CI savings). This means Scalpel *correctly* marks `app` as affected by any serdes
change, so all 6 `app` shards still run for serdes-only PRs. Savings landed
unevenly:

| PR scope | Savings |
|----------|---------|
| `app/src/` only | Biggest: 1/41 tested, 40 skipped |
| `java-sdk/` only | Large: ~2/41 tested |
| `common/` | Moderate: 30/41 tested, 11 skipped |
| `serdes/` only | Modest: non-`app` shard benefits, all 6 `app` shards still run |
| `pom.xml` version bump | Variable: depends which modules use the dependency |

## The shadow group's misleading n=1 timing table

The shadow group (7 parallel unit-test shards running Scalpel in `skip-tests` mode
alongside the existing control group, mode: compile everything, skip tests only on
unaffected modules) went live via PR #8442. Early single-run comparisons looked like
a real, if modest, win -- exactly the kind of premature signal `03-experiments.md`
warns against trusting. The eventual disciplined measurement (N=2 clean runs, both
groups fully passing):

- Run 30578645392 (PR #8627, `app`+`common` changes): 41.0m control vs. 39.6m
  Scalpel (**-1.5m, -3.6%**)
- Run 30668221130 (renovate `setup-java` bump): 40.7m control vs. 40.3m Scalpel
  (**-0.4m, -1.1%**)
- Delta distribution: mean -45s, **within the measured +/-30s runner noise floor**

A team that stopped at the first of these two runs would have reported a 3.6%
win. The second run alone cut that number by two-thirds. Neither run, individually,
would have supported a confident claim either way -- which is the entire point of
`03-experiments.md`'s "control group, shadow group" and "noise floor" sections.

## Structural analysis: the number that actually decided it

**PR distribution, 40 most recent merged PRs, classified by `classify-prs.sh` (the
script this playbook's `tools/assess-pr-mix.sh` generalizes):**

- 52.5% (21/40) touch `app`'s dependency closure (Scalpel marks all modules
  affected)
- 20.0% (8/40) trigger unit shards but don't touch the `app` closure -- **and all 8
  were CI or dependency-bump changes; zero were `schema-util/`, `serdes/`, or `cli`
  source changes**
- 27.5% (11/40) don't trigger unit shards at all (UI, docs)

The genuine beneficiary class -- PRs touching only `cli`, `mcp`, `serdes`, or
`distro` without touching the `app` closure, the exact scenario the stress tests
proved Scalpel handles well -- was **0% of the sample**. Combined with test-weight
distribution (`app` holds 49.4% of the reactor's test files, per
`playbook/01-assess-first.md` Measurement 1) and the narrow closure width relative to
the reactor (Measurement 2's `test`-scope serdes edge), the technique's ceiling was
structurally close to zero on this repo, independent of the timing noise-floor
result.

**Accuracy (8 runs with both groups):** 0 false negatives (Scalpel never passed
where the control group failed) -- correctness was never in question. 2 runs (25%)
had Scalpel-specific failures attributed to reactor-ordering noise, not real test
gaps.

**Compute cost:** actual ~4.5h/week (median 17m/run, ~16% of PR runs triggered
Scalpel shards), against an original estimate of 84h/week -- an 18x overestimate.
The shadow group was cheaper to run than initially budgeted, which made the decision
to retire it purely a benefit-side call, not a cost-side one.

**Dependency hygiene check:** `maven-dependency-plugin:analyze` confirmed `app`'s
dependency graph wasn't artificially inflated by declaring unused dependencies --
the narrow-ceiling result wasn't an artifact of pom bloat that a cleanup could have
fixed.

## Retirement and the `mode=report` compromise

**Why it didn't work, in one sentence:** structural mismatch between Scalpel's
`skip-tests` mode and the project's shard configuration -- all 6 `app` shards use
`-pl app -am`, which pulls app's entire dependency tree into the reactor regardless
of what Scalpel's affected-module analysis concludes, so the "skip" only ever applied
to modules the shard command wasn't going to build slowly anyway (11 modules, 0-5
test files each, 16 total -- negligible against the reactor's 615 test files).

**What was kept, rather than a wholesale rollback:**
- Scalpel 0.3.9 in `.mvn/extensions.xml`, disabled by default: zero cost to local
  builds.
- A `scalpel-report` CI job (PR #9131) running `mode=report` (JSON output only, no
  test skipping, ~2 minutes): a diagnostic, not a gate.
- An upstream contribution (`maveniverse/scalpel#46`, a `failSafe` fix, merged in
  0.3.9): the evaluation produced a real improvement to the tool even though the
  project didn't end up depending on it for test-skipping.
- The analysis scripts themselves (`scripts/classify-prs.sh`,
  `scripts/scalpel-timing-history.sh`, `scripts/scalpel-accuracy-check.sh`), which
  remain in the source `apicurio-registry` repo. This playbook's `tools/` directory
  generalizes two of the three patterns: `classify-prs.sh` into
  `tools/assess-pr-mix.sh`, and the timing-history approach into
  `tools/assess-job-timings.sh`. The accuracy-checker (job-conclusion comparison
  across a control/shadow pair) was **not** generalized -- it's tracked as future
  work in `backlog/`, not silently dropped.

## Lessons (verbatim from the retrospective, Discussion #8364)

1. Analyze the dependency graph and shard structure before investing in
   build-time optimization tools.
2. Hub-and-spoke module structures limit module-level optimizations. The savings
   live in the sharding strategy, not in smarter skip logic layered on top of a
   shard command that already pulls in the whole hub closure.
3. Path-filter-based shard skipping in the Decide job is a simpler, more effective
   alternative -- for this project's specific structure. Not a universal claim; see
   `playbook/02-techniques.md`'s note on this same sentence.
