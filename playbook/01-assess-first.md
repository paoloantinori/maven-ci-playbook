# 01 -- Assess First

The thesis of this playbook: **a CI optimization technique's value on your project is
decided by measurable structural properties of your project, not by how clever the
technique is or how well it worked somewhere else.** Before adopting anything from
`02-techniques.md`, take four measurements. Each one answers a specific yes/no
question that disqualifies or qualifies a class of techniques. Skipping a measurement
means adopting on vibes, and vibes is how a team spends weeks integrating an
affected-module tool only to retire it (see `case-studies/scalpel-affected-modules.md`).

All four measurements below are illustrated with real numbers from Apicurio Registry
(`Apicurio/apicurio-registry`), gathered while researching this playbook. Numbers
specific to that repo are labeled as such; they are a worked example, not a claim
about your repo.

## Measurement 1: per-module test-file distribution and hub detection

**Why:** Any technique that skips tests at module granularity (Scalpel, Google's
`get-changed-files`-style affected-module tooling, hand-rolled path filters that map
1:1 to modules) has a ceiling set by where your test files actually live. If one
module holds a large share of the reactor's tests, that module's tests will keep
running on most PRs regardless of how precise the *skip* decision is, because most
PRs will touch something in that module's dependency closure (see Measurement 2).

**How:** `tools/assess-test-weight.sh <repo-root>`. It counts `src/test/**/*.java`
(and `.kt`) files per top-level module directory, rolling nested layouts
(`category/module/`) up to the category, and flags any module holding more than a
configurable threshold (default 40%) of the reactor's total as a **hub**.

**What it drives:** if a hub exists, don't budget for module-level skipping savings
on PRs that touch the hub or its closure -- budget instead for sharding strategy
improvements (splitting the hub's own test suite into faster parallel shards), which
is orthogonal to affected-module detection and pays off regardless of what the rest
of the reactor looks like.

**Worked example (Apicurio Registry, measured 2026-08-03 against `origin/main` at
`4cc70df7` -- see the tooling note below for the earlier, superseded reading):**

```
$ ./tools/assess-test-weight.sh /path/to/apicurio-registry
Module test-file distribution for: /path/to/apicurio-registry
Total test files: 625

MODULE                            FILES    SHARE
------------------------------------------------------------
app                                 304    48.6%
integration-tests                   101    16.2%
schema-util                          58     9.3%
operator                             54     8.6%
...
serdes                               10     1.6%
...
=== Hub detection (threshold: 40%) ===
HUB: app holds 48.6% of test files (> 40% threshold).
```

`app` alone holds just under half the reactor's test files (625 total across 20
top-level modules, as of 2026-08-03). This single number predicts most of what
follows in Measurement 2 and in `case-studies/scalpel-affected-modules.md`: any
technique whose ceiling is "skip the hub's tests when the hub itself is untouched"
is capped well below its headline number, because so much of the reactor exists to
be exercised by the hub.

**Tooling note:** an earlier draft of this measurement reported 615 files across 19
modules, missing `serdes/` (10 test files) entirely. Two bugs compounded: (1) the
tool's category-detection glob was depth-capped and `serdes/`'s own modules sit at
`serdes/kafka/avro-serde/pom.xml`, one level deeper than the cap allowed, so the
category was silently dropped rather than undercounted -- no row at all, not a low
one; (2) fixing that by removing the depth cap then exposed a second, sharper bug:
`find | grep -q .` under this script's `set -o pipefail` deterministically returns
false even when a match exists, because `grep -q` exits on the first match, `find`
gets SIGPIPE while still traversing, and `pipefail` reports that as the pipeline's
(non-zero) exit status. `tools/assess-test-weight.sh` now uses `find ... -print
-quit` for existence checks instead of piping into `grep -q`, which sidesteps the
interaction entirely.

A third defect was fixed after that correction shipped: the tool walked only the
directories *under* the reactor root, so test files in the root module's own
`src/test/**` were counted in neither the rows nor the denominator. That is the same
failure mode as the depth cap, one level up. Because every SHARE is a fraction of
the total, a short denominator inflates every module's share and can flip the hub
verdict on a reactor whose root is a real module rather than an aggregator. Apicurio
Registry's root is a pure aggregator (`<packaging>pom</packaging>`, no `src/`
directory at all), so this fix moved nothing here: re-running the fixed tool on
2026-08-03 reproduced 625 files across 20 modules and `app` at 48.6%, unchanged.
That is a confirmation of the numbers above, not a third reading of them. On a
reactor whose root does hold tests, expect it to change every share.

The history is worth keeping for what the arithmetic shows about how a wrong figure
propagates. `app`'s own count was never wrong: it was 304 files at every stage. The
615-era share of 49.4% is exactly 304/615, and the corrected 48.6% is exactly
304/625. A single missing category in the denominator moved a headline percentage
without touching the module it described, which is why the fix is a re-derivation
from the raw counts rather than an edit to the percentage.

## Measurement 2: module dependency closure shape, including profile-activated deps

**Why:** Affected-module detection tools (Scalpel, Maven's own reactor make-like
mode, GIB-style tools ported from Bazel/Gradle) walk the POM dependency graph, not
your intuition about which modules are "related." A hub module that `test`-scope
depends on many library modules (common in Quarkus projects using `@QuarkusTest`
integration tests that live in the main application module) makes those library
modules part of the hub's closure -- so a change to any of them still triggers the
hub's tests. This is invisible until you actually walk the graph, and it is *also*
invisible if you only check `compile`-scope dependencies: test-scope deps count for
affected-module tools, and profile-activated dependencies (e.g. a `-Dfull` profile
that adds otherwise-dormant modules to the reactor) change the graph shape depending
on which profile CI invokes.

**How:** there is no single script for this in `tools/` (the shape is project-
specific enough that a `mvn dependency:tree` per module, or the affected-module
tool's own dry-run/report mode, is the right instrument) -- but the questions to
answer are fixed:
1. Which modules does the hub `test`-scope depend on, not just `compile`-scope?
2. Does a build profile (release profile, `-Dfull`, a native-image profile) add
   modules or dependencies that aren't visible in the default reactor?
3. What fraction of the reactor sits inside the hub's closure once both of the above
   are counted?

**What it drives:** if the hub's closure covers most of the reactor, an
affected-module tool's *skip* set shrinks to whatever's left outside the closure --
and Measurement 3 tells you how often PRs land there.

**Worked example, re-derived live (Apicurio Registry, `mvn dependency:tree
-Dscope=test -pl app -am`, 2026-08-01) -- distinguishing direct, transitive, and
test-scope precisely, because the closure's *shape* is exactly the thing that
determines an affected-module tool's skip set:**

- **Direct `compile`-scope `io.apicurio` deps of `app`:** `common`,
  `schema-util-provider`, `contracts-rules`, `config-definitions`, `config-index`,
  `utils-import-export`, `protobuf-schema-utilities` (plus `config-index-deployment`
  at `provided` scope).
- **`schema-util-*` is transitive, not direct, and only one edge wide.** `app`
  declares exactly one direct dependency into that family --
  `schema-util-provider` -- which itself pulls in the other 13 `schema-util-*`
  artifacts (common, json, protobuf, asyncapi, avro, graphql, kconnect, openapi,
  openrpc, wsdl, xml, xsd, iceberg, thrift) transitively. A PR that touches
  `schema-util-provider` itself lands the same as a direct-dependency change; a PR
  that touches one of the 13 leaves is one hop further down the graph, but Maven
  (and any affected-module tool walking it) still marks `app` affected either way.
- **`schema-resolver` is transitive, at `test` scope, three hops down.** It is not a
  direct dependency of `app` at all. It arrives via
  `avro-serde-kafka` (test) -> `serde-kafka-common` -> `serde-common` ->
  `schema-resolver`.
- **`java-sdk` (and `v2-java-sdk`) are `test`-scope**, not `compile`-scope --
  confirmed directly in `app/pom.xml`, not inferred. A `compile`-scope-only read of
  the closure would miss both entirely.
- **`schema-validation` is not in `app`'s closure at all**, direct or transitive --
  absent from the full `dependency:tree -Dscope=test` output. It's a sibling module
  in the default reactor, not a dependency of the hub.
- **No NATS serde dependency exists in `app`'s closure.** `app` test-depends on the
  Kafka avro/protobuf/jsonschema serdes and the Pulsar avro serde
  (`avro-serde-pulsar`), but not `serdes/nats/avro-serde` -- that module builds as
  part of the default reactor (see module counts below) but nothing in `app` depends
  on it.
- **Default reactor: 57 modules. `-Dfull`: 67 modules** -- both counted directly from
  `./mvnw validate`'s "Reactor Build Order" output (not from a module-count estimate),
  confirming the `-Dfull` profile activates 10 additional modules (`cli`, `distro`
  and its two sub-modules, `docs` and its two sub-modules, `go-sdk`, `mcp`, and the
  `operator` family -- the exact additions vary by which profile-gated block a given
  module's `<module>` entry sits in; the two counts themselves are what matters for
  Measurement 2).

**Historical snapshot, kept for the record (Discussion #8364, stress-tested against
a since-changed reactor state):** *"`app` `test`-scope depends on all Kafka/NATS/
Pulsar serde modules... Stress-testing 8 scenarios against this graph found: a
`common/` change marks 30 of 41 modules affected, a `serdes/` change marks only 2 of
41 as directly affected but leaves all 6 `app` shards running anyway."* The 41-module
reactor size and the NATS-serde claim in that snapshot no longer match the live
checkout (57/67 modules today; no NATS dependency found in `app`'s closure on
re-derivation). This isn't a correction of the original research -- the reactor grew
and the dependency graph shifted in the months since that snapshot was taken, which
is normal for an active repository.

**The mini-lesson this drift teaches, independent of either number being "right":**
a discussion comment, a research note, even this playbook's own prior draft, is a
snapshot with a timestamp, not a live view. Before citing a dependency-closure claim
in an assessment report, re-derive it against the actual checkout you're assessing
(`dependency:tree`, or the affected-module tool's own report mode) rather than
trusting a description of the graph from even a few months back. The structural
*conclusion* here didn't change (the closure is still narrow relative to the
reactor, `schema-validation` is still fully outside it, the hub's `test`-scope edges
still pull in the serde family) -- but two specific factual claims inside it did, and
only re-measuring caught that.

## Measurement 3: PR mix over a real window, against your repo's actual CI path filters

**Why:** Measurements 1 and 2 describe the *ceiling*. Measurement 3 tells you how
often real PRs land inside it. A technique that only helps PRs outside the hub's
closure is worthless if that's a vanishingly small fraction of actual merged PRs --
and you cannot know that fraction without sampling real PR diffs against your CI's
real path filters (the ones your `dorny/paths-filter` block, or equivalent, already
encodes -- don't invent new categories, reuse the ones that already gate your jobs).

**How:** `tools/assess-pr-mix.sh --repo OWNER/NAME --config FILE --since DATE
--limit N`. The config file (see `tools/pr-mix-config.example.conf`) defines three
`grep -E` pattern sets pulled directly from your CI workflow: `JAVA_PATTERNS` (what
triggers your unit-test job), `CI_PATTERNS` (workflow-file-only changes), and
`HUB_CLOSURE_PATTERNS` (the hub's dependency closure from Measurement 2). Each merged
PR's changed files are classified into `HUB_AFFECTED`, `BENEFICIARY` (would benefit
from module-level skipping), `CI_ONLY`, or `NO_UNIT`.

**What it drives:** the `BENEFICIARY` percentage is the real, empirical ceiling for
any module-level test-skipping technique on your repo. Compare it against the
technique's implementation and maintenance cost (a Maven core extension with its own
version upgrades and edge cases, in Scalpel's case) before adopting.

**Worked example (Apicurio Registry, 40 most recent merged PRs, Discussion #8364):**

| PR class | Share |
|----------|-------|
| Touches `app`'s dependency closure (`HUB_AFFECTED`) | 52.5% (21/40) |
| Triggers unit tests, doesn't touch closure (`BENEFICIARY`-eligible) | 20.0% (8/40) |
| Doesn't trigger unit tests at all (`NO_UNIT`) | 27.5% (11/40) |

The 20% figure looks promising until you read what's inside it: **all 8 were CI or
dependency-bump changes; zero were `schema-util/`, `serdes/`, or `cli` source
changes** -- the module categories an affected-module tool would actually need to see
traffic in to pay off. The genuine beneficiary share, the thing the technique was
supposed to help with, was 0% of the sample. This is the number that ultimately
retired the Scalpel shadow group; see `case-studies/scalpel-affected-modules.md` for
the full arc.

A smaller re-run of the tool against 15 PRs from 2026-07-20 onward reproduced the
same pattern: 7 `HUB_AFFECTED`, 2 `CI_ONLY`, 6 `NO_UNIT`, **0 `BENEFICIARY`**.

## Measurement 4: baseline per-job timings, with variance awareness

**Why:** a single CI run's timing is one sample from a noisy distribution, not a
baseline. Runner variance (shared GitHub Actions runners, cold vs. warm OS-level
caches outside your control), and -- specific to Maven -- log interleaving under
parallel builds (`-T` flags), both corrupt naive before/after comparisons. An N=1
"it got faster" claim is not evidence; it is often just noise, and noise-floor-sized
"wins" are exactly the kind of result that later gets retracted once more samples
come in (see `playbook/03-experiments.md` and the Scalpel case study's misleading
n=1 timing table).

**How:** `tools/assess-job-timings.sh --repo OWNER/NAME --workflow NAME`, in two
modes:
- `--run RUN_ID`: per-job duration for one run (a snapshot, not a baseline by
  itself).
- `--runs N`: scans the N latest completed runs and reports per-job mean/min/max/
  stddev, skipping jobs with zero or missing timestamps (a skipped job is not a
  fast job -- counting it as zero duration would bias the mean down).

**What it drives:** don't accept a before/after delta unless it clears the stddev
from a multi-run baseline, not just clears zero. If a job's stddev is a large
fraction of its mean, a single comparison run tells you almost nothing.

**Worked example (Apicurio Registry, `Verify` workflow, N=14 completed runs
scanned out of the 40 most recent):**

| Job | N | Mean | Min | Max | Stddev |
|-----|---|------|-----|-----|--------|
| Unit Tests (Scalpel) / app-other | 4 | 8m14s | 1m35s | 14m51s | **5m59s** |
| Unit Tests (Scalpel) / app-kafkasql | 4 | 3m40s | 1m03s | 6m07s | **2m26s** |
| Integration Tests / h2-default | 5 | 12m33s | 11m49s | 13m06s | 0m29s |
| Unit Tests / app-gitops | 4 | 3m31s | 3m20s | 3m43s | 0m08s |

The Scalpel shadow shards' stddev is close to their own mean (because the shard's
duration depends entirely on whether that PR's diff happened to mark the shard
affected -- a structural bimodal distribution, not gaussian noise around one number).
A stable, low-variance job like `Unit Tests / app-gitops` (stddev 8s on a 3m31s mean)
is safe to judge from two or three runs. The Scalpel shards are not safe to judge
from one run each, which is exactly the mistake the original n=1 comparison in
Discussion #8364 made before the shadow group ran long enough to reveal it (see
`case-studies/scalpel-affected-modules.md`).

Separately, watch for cross-run baseline drift that has nothing to do with the
technique under test: Apicurio Registry's CI time nearly doubled (43m -> 91m) over
three days in July 2026 from Maven cache-key fragmentation (a `setup-java` /
`hashFiles('**/pom.xml')` interaction with downloaded build artifacts), unrelated to
any of the optimizations being evaluated at the time. Without a maintained baseline
history, 91 minutes would have been silently accepted as the new normal. See
Discussion #8364's "Post-Mortem: CI Regression Jul 20-22" for the full account.

## Summary: the decision table

| Measurement | Disqualifies | Qualifies |
|-------------|--------------|-----------|
| 1. Test-weight / hub | A dominant hub (>40%) caps module-skip ceiling regardless of technique precision | No hub, or tests spread evenly: module-skip ceiling is higher |
| 2. Dependency closure | Hub's closure covers most of the reactor (test-scope + profile deps counted) | Hub's closure is narrow; many modules are truly independent |
| 3. PR mix | Beneficiary share (source changes outside closure) is near zero | Beneficiary share is a meaningful, recurring fraction of real PRs |
| 4. Job timing variance | Any candidate "win" that doesn't clear the multi-run stddev | A delta that consistently clears stddev across N>=3 runs |

If measurements 1-3 all point toward "disqualified," don't run the experiment in
`playbook/03-experiments.md` at all -- you already have the answer, and the honest
move is to document it as a negative result (see `case-studies/scalpel-affected-modules.md`)
rather than spend the shadow-mode compute to rediscover it.
