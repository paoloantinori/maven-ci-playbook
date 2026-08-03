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

**How:** `tools/assess-test-weight.sh <repo-root> --sensitivity`. It counts
`src/test/**/*.java` (and `.kt`) files per top-level module directory, rolling
nested layouts (`category/module/`) up to the category, and flags any module
holding more than a configurable threshold (default 40%) of the reactor's total as
a **hub**. That 40% is a heuristic starting point with no derivation behind it,
and an attempt to ground it against nine public reactors failed to find a break
there; `--sensitivity` prints the flagged set across a ladder of thresholds so you
can see whether your verdict is your reactor's or the constant's. Read "Where the
40% default comes from" at the end of this section before you quote the hub flag
in a report.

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

### Where the 40% default comes from

It is a heuristic starting point with no derivation behind it. It was not computed
from a model of PR distributions, it is not attributable to either source
discussion, and it was never sensitivity-tested before it shipped as this tool's
default. On the one repository this playbook originally measured it did not
matter, because `app` at 48.6% clears it comfortably, and that is precisely why it
went unexamined. It is the sharpest form of this playbook's n=1 problem: one
project's shape frozen into a default that silently applies to every other
project.

An attempt to ground it empirically is recorded below. It did not succeed. The
numbers are published rather than dropped, on the standard `CONTRIBUTING.md` rule
7 sets: a measurement that refutes your own default is the useful kind.

**The measurement (nine public Maven reactors, 2026-08-03).** Each was
shallow-cloned outside this repository (`git clone --depth 1 --single-branch`, so
the commit below is that day's default-branch tip) and measured with
`tools/assess-test-weight.sh` at its defaults. Every total below was independently
recomputed with a plain `find` over the whole checkout and matched the tool's
total exactly, so no test file fell outside a counted module row in any of the
nine.

| Reactor | Clone commit | Test files | Largest row | Share |
|---------|--------------|-----------:|-------------|------:|
| `apache/zookeeper` | `53a78e36` | 443 | `zookeeper-server` | 92.6% |
| `apache/camel` | `0be1b361` | 13150 | `components` | 68.4% |
| `quarkusio/quarkus` | `ef217422` | 11534 | `extensions` | 57.2% |
| `strimzi/strimzi-kafka-operator` | `7c069509` | 399 | `cluster-operator` | 50.9% |
| `Apicurio/apicurio-registry` | `bc9e4b7c` | 625 | `app` | 48.6% |
| `infinispan/infinispan` | `69c8c906` | 2996 | `core` | 40.1% |
| `keycloak/keycloak` | `a3a37df6` | 1887 | `testsuite` | 37.8% |
| `apache/flink` | `12197ea9` | 5243 | `flink-runtime` | 37.4% |
| `debezium/debezium` | `c39ebdec` | 1105 | `debezium-connector-jdbc` | 16.8% |

Apicurio Registry is in the table as a ninth data point measured the same way as
the rest. Its commit is not the `4cc70df7` used earlier in this section, and it
still reads 304 of 625 at 48.6%, so the worked example above is confirmed at a
second commit rather than restated from it.

**What the distribution shows: no break at 40, and 40 is the worst available place
to cut.** Ascending, the nine shares are 16.8, 37.4, 37.8, 40.1, 48.6, 50.9, 57.2,
68.4 and 92.6. The gaps between consecutive values are 20.6, 0.4, 2.3, 8.5, 2.3,
6.3, 11.2 and 24.2 points. One wide gap exists in the region where a threshold
could plausibly sit, the 20.6 points between Debezium at 16.8% and Flink at 37.4%.
The 40% default sits instead in the tightest cluster in the sample: four of the
nine reactors (37.4, 37.8, 40.1, 48.6) fall inside a band 11.2 points wide that
straddles it. A threshold is a cut, and a cut is defensible where the data is
sparse. This data is at its densest exactly where the cut currently is.

If this sample alone had to choose, it would put the line in the empty band
between 17% and 37%, which flags eight of the nine reactors and separates only
Debezium. That is not a better answer. It is a different arbitrary one, drawn from
n=9, and it would call almost every large Java reactor hub-dominated, which
empties the flag of information.

**The near-the-line cases are the whole point.** Infinispan's `core` is flagged at
40.1%, which is 1202 of 2996 test files. It clears the line by 0.12 of a
percentage point, under four test files out of nearly three thousand. Flink's
`flink-runtime` (37.4%) and Keycloak's `testsuite` (37.8%) are not flagged, and a
threshold three points lower, at 37%, would flag both. Three of the nine verdicts
turn on where the constant is placed to within a few points, and nothing measured
here justifies placing it anywhere in particular.

**A confound worth naming, because it inflates three of the nine rows.** The tool's
unit is a top-level row, and for a nested layout that row is a whole category
directory rolled up (see the counting rule in the script's header). Camel's
`components` contains 495 POMs, Quarkus's `extensions` contains 921, and
Keycloak's `testsuite` contains 32. None of those is a hub in this measurement's
sense. A hub is one module whose dependency closure drags the reactor in behind
it, and a category of several hundred independent sibling modules is the opposite
structure, the one module-level skipping exists to exploit. The other six rows are
single modules with exactly one POM each, checked directly. On those six alone the
shares are 92.6, 50.9, 48.6, 40.1, 37.4 and 16.8, which has the same shape and the
same missing gap at 40, so dropping the three category rows does not rescue the
threshold either. Treat a category row as a question rather than a verdict: the
tool now answers it directly, because a rolled-up row that clears the threshold is
reported as `AGGREGATE` rather than `HUB`, with the largest single member named
and its share printed against the reactor total (so it is comparable to the
threshold). The decision that follows from this: **an aggregate cannot be a hub.**
A hub is one module whose dependency closure drags the reactor in behind it, and a
category of several hundred independent sibling modules is the opposite structure,
the one module-level skipping exists to exploit. So the tool draws no hub verdict
for an aggregate row, and an assessment must not either.

Both drill-downs were run and both answer "spreads": inside Camel's `components`
(494 member modules) the largest member is `camel-spring-parent` at 968 files,
7.4% of the 13150 reactor total, and inside Quarkus's `extensions` (920 member
modules) it is `resteasy-reactive` at 1163 files, 10.1% of the 11534 reactor
total. (The share is of the whole reactor, not of the aggregate's own subtotal:
968 of Camel's 8998 `components` files is 10.8%, and 1163 of Quarkus's 6597
`extensions` files is 17.6%, but only the reactor-total share answers the question
"does any single module clear the threshold?", and neither does.) Neither reactor
has a hub at all in this measurement's sense, and before the fix the tool called
both hub-dominated.

**What to do instead of trusting the default.** Run `tools/assess-test-weight.sh
<repo-root> --sensitivity`, which prints the flagged set at 25, 30, 35, 40, 45, 50
and 60 percent, plus your own threshold if you passed one. If the flagged set is
identical across that ladder, the constant is doing no work and the verdict is
your reactor's; Debezium (never flagged) and ZooKeeper (flagged at every rung) are
both in that position. If the set changes, say so in the assessment rather than
quoting the flag: Infinispan flips between the 40 and 45 rungs, Flink and Keycloak
between 35 and 40, and for those three "hub" is a statement about the threshold.
The measurement that survives either way is the raw one, "the largest module holds
X% of the reactor's test files", and it is Measurements 2 and 3 that actually
disqualified the technique on Apicurio Registry. Measurement 1 sizes the ceiling.
It does not set it.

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

**How:** `tools/assess-dependency-closure.sh <repo-root> [--hub MODULE] [--profile
SPEC]`. It wraps `mvn dependency:tree -Dscope=test -pl <hub> -am` plus the two `mvn
validate` runs whose "Reactor Build Order" blocks give the module counts, and keeps
direct, test-scope and transitive members in separate lists. An affected-module
tool's own dry-run/report mode answers the same questions if you already run one.
Either way the questions are fixed:
1. Which modules does the hub `test`-scope depend on, not just `compile`-scope?
2. Does a build profile (release profile, `-Dfull`, a native-image profile) add
   modules or dependencies that aren't visible in the default reactor?
3. What fraction of the reactor sits inside the hub's closure once both of the above
   are counted?

**What it drives:** if the hub's closure covers most of the reactor, an
affected-module tool's *skip* set shrinks to whatever's left outside the closure --
and Measurement 3 tells you how often PRs land there.

**Worked example, re-derived live (Apicurio Registry, `mvn dependency:tree
-Dscope=test -pl app -am`, first derived by hand 2026-08-01 and re-derived
2026-08-03 with `tools/assess-dependency-closure.sh`, which moved four figures in
this section -- see "Figures corrected" at the end of it) --
distinguishing direct, transitive, and test-scope precisely, because the closure's
*shape* is exactly the thing that determines an affected-module tool's skip set:**

- **Direct `compile`-scope `io.apicurio` deps of `app`:** `common`,
  `schema-util-provider`, `contracts-rules`, `config-definitions`, `config-index`,
  `utils-import-export`, `protobuf-schema-utilities` (plus `config-index-deployment`
  at `provided` scope).
- **`schema-util-*` is transitive, not direct, and only one edge wide.** `app`
  declares exactly one direct dependency into that family --
  `schema-util-provider` -- which itself pulls in the other 14 `schema-util-*`
  artifacts (common, json, protobuf, asyncapi, avro, graphql, kconnect, openapi,
  openrpc, wsdl, xml, xsd, iceberg, thrift) transitively, each of them two hops from
  `app`. A PR that touches `schema-util-provider` itself lands the same as a
  direct-dependency change; a PR that touches one of the 14 leaves is one hop
  further down the graph, but Maven (and any affected-module tool walking it) still
  marks `app` affected either way.
- **`schema-resolver` is transitive, at `test` scope, four hops down.** It is not a
  direct dependency of `app` at all. It arrives via
  `avro-serde-kafka` (test) -> `serde-kafka-common` -> `serde-common` ->
  `schema-resolver`. That chain is four POM edges, counting the first one out of
  `app` itself; it is the deepest member of the closure, and every module on it is
  at `test` scope.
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
  `./mvnw validate`'s "Reactor Build Order" output (not from a module-count estimate).
  The 10 modules `-Dfull` adds, obtained 2026-08-03 by diffing the two build orders
  rather than by reading the root POM: `go-sdk`, `mcp`, the four `operator` modules
  (`operator` and its `model`, `controller`, `olm-tests` children),
  `console-plugin/backend`, and `utils/exportConfluent`, `utils/extra-tests`,
  `utils/flink`.

**Read the build orders, not the profile's `<module>` list.** An earlier version of
that bullet named `cli`, `distro` and its two sub-modules, and `docs` and its two
sub-modules among the additions. All seven are in the *default* reactor, and the
mistake is instructive because the root POM appears to say otherwise. Apicurio
Registry's `full` profile lists 23 modules, and 16 of them are also listed by a
`non-essential` profile whose activation is `<property><name>!local</name></property>`,
so `non-essential` is on unless you pass `-Dlocal` and those 16 are in the default
reactor already. Maven builds each module once, so `-Dfull` adds only the 7
`<module>` entries unique to it, which expand to 10 reactor modules once the
`operator` aggregator's three children are counted. Read the profile block and you
get 23 or 7; the answer is 10, and only diffing two "Reactor Build Order" outputs
hands it to you directly. The general form: a `<module>` may be listed by more than
one profile, and a profile may be activated by the *absence* of a property, so
neither the overlap nor the activation is visible in the profile block you happen to
be reading. Count the reactor twice, once per invocation you care about, and
subtract.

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
(`tools/assess-dependency-closure.sh`, or the affected-module tool's own report
mode) rather than trusting a description of the graph from even a few months back.
The structural *conclusion* here didn't change: `schema-validation` is still fully
outside the closure, the hub's `test`-scope edges still pull in the serde family,
and an affected-module tool is still disqualified on this repo. The stated reason
did change, and it inverted. **`app`'s closure is not narrow. Measured 2026-08-03 it
is 41 of the 57 default-reactor modules, 71.9%, and 41 of 67 with `-Dfull` active,
61.2%; only 26 modules of the `-Dfull` reactor sit outside it at all.** That is the
*disqualifying* cell of the decision table below, "hub's closure covers most of the
reactor", not the qualifying one next to it. Measurement 3 then puts the genuine
beneficiary share, a source change confined to those outside modules, at 0% of its
sample. The verdict this section reaches was right; the sentence that used to
justify it said the opposite of what the graph does.

**Figures corrected (2026-08-03).** `tools/assess-dependency-closure.sh` was pointed
at the checkout this section describes and disagreed with the section in four places.
All four are corrected above; the superseded readings are recorded here rather than
quietly dropped, on the standard that `playbook/03-experiments.md` sets in "When your
own published number fails the audit".

1. *"The closure is still narrow relative to the reactor"* was refuted, not adjusted.
   It is 41 of 57, 71.9%. This is the one that mattered: it is the sentence a reader
   takes away, and it argued the qualifying case while every number in the section
   argued the disqualifying one. No count published here ever supported it.
2. The `-Dfull` enumeration was stale, and wrong in a way the root POM invites; see
   the build-order note above. The counts themselves, 57 and 67, were right at every
   stage and are unchanged.
3. `schema-resolver` was called three hops. The chain printed on the same bullet has
   four edges.
4. `schema-util-provider` was said to pull in "the other 13" artifacts. The
   parenthetical on the next line lists 14 names, and `schema-util/` holds 15 module
   directories: `util-provider` plus those 14.

Errors 3 and 4 needed no tooling to find. In both cases the numeral contradicted the
material printed beside it, in the same bullet. That is worth noticing about a
document of this kind: a figure that nothing recomputes drifts away from the text
around it, and the drift surfaces as internal inconsistency well before anyone re-runs
the measurement. Error 1 is the sharper lesson. This section's own advice is to
re-derive against the checkout instead of trusting a description of the graph, and the
sentence that got it wrong is the one summarizing that advice.

**Provenance of the figures above.** One run of `tools/assess-dependency-closure.sh
<repo> --profile -Dfull` on 2026-08-03, against a checkout at `608f10bd7`, which is
`origin/main`'s `4cc70df77` (the commit Measurement 1 used) plus two integration-test
source files and no POM changes. That run exits 2 by design: `dependency:tree` cannot
read the POMs of `com.github.jknack:handlebars` and `handlebars-helpers`, so it
declares the closure a lower bound rather than let a silently truncated tree pass as
final. The manual check the tool prescribes for that case was run here. Neither POM
declares an `io.apicurio` dependency, so no reactor module is hidden beneath them and
41 is the closure, not a floor.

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

**Correction to the shipped config, not to the table above (2026-08-03):**
`tools/pr-mix-config.example.conf` shipped a hand-transcribed
`HUB_CLOSURE_PATTERNS` that did not describe `app`'s closure. Re-deriving it with
`tools/assess-dependency-closure.sh` found 13 of the 41 closure members
unmatched, including the whole Kafka and Pulsar serde family that the config's
own comment had asserted was *outside* the closure. **The percentages above do
not move.** The 40-PR sample contains zero `serdes/` source PRs, which is exactly
what the paragraph above records about its `BENEFICIARY` set (all 8 were CI or
dependency-bump changes), so no PR in it lands on a member the old pattern
missed. That sample was not re-run; what makes it unaffected is its own recorded
breakdown.

Anyone who re-ran the tool with the shipped config over a *different* window had
no such protection, and the error ran in the dangerous direction. An unmatched
closure member classifies `BENEFICIARY` rather than `HUB_AFFECTED`, which inflates
the beneficiary share, and the beneficiary share is the number the decision table
below uses to decide adoption. A config defect on this line therefore argues for
adopting a technique the measurement should disqualify. The config is now
generated from the measured closure instead of transcribed out of it, and it
carries the full before-and-after, including the two members the old pattern
matched only by an unanchored-substring accident and the one module outside the
closure that it over-matched the same way.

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
| 1. Test-weight / hub | A dominant hub caps the module-skip ceiling regardless of technique precision. The >40% default that flags one is a heuristic, not a measured cut | No hub, or tests spread evenly: module-skip ceiling is higher |
| 2. Dependency closure | Hub's closure covers most of the reactor (test-scope + profile deps counted) | Hub's closure is narrow; many modules are truly independent |
| 3. PR mix | Beneficiary share (source changes outside closure) is near zero | Beneficiary share is a meaningful, recurring fraction of real PRs |
| 4. Job timing variance | Any candidate "win" that doesn't clear the multi-run stddev | A delta that consistently clears stddev across N>=3 runs |

Row 1 is the weakest row in this table and it is the only one whose cell turns on
a constant nobody derived. Nine public reactors measured on 2026-08-03 put no
distributional break at 40% (see "Where the 40% default comes from"), so run
`--sensitivity` before letting row 1 carry a decision on its own. Rows 2 and 3
carry no such constant: they compare a closure against its own reactor and a
beneficiary share against its own PR sample, and they are what disqualified the
technique on Apicurio Registry.

If measurements 1-3 all point toward "disqualified," don't run the experiment in
`playbook/03-experiments.md` at all -- you already have the answer, and the honest
move is to document it as a negative result (see `case-studies/scalpel-affected-modules.md`)
rather than spend the shadow-mode compute to rediscover it.
