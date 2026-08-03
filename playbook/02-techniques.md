# 02 -- Technique Catalog

Sourced from Discussion #8365 ("Maven CI Optimization Techniques -- Cross-Project
Comparison", 44 OSS projects surveyed, June-July 2026) and Discussion #8364 ("CI Build
Optimization -- Timing Baselines and Measured Impact"), both from
`Apicurio/apicurio-registry`. Every technique below is annotated with applicability
conditions: what structural property (from `01-assess-first.md`) has to be true of
your project before this technique is worth evaluating, and what disqualifies it.
Numbers are labeled by source; inferences are labeled as such.

**Ecosystem scope of this catalog.** The survey behind it (Discussion #8365)
covered 44 Java/Maven/Gradle projects, while every before/after figure it carries
as measured evidence was taken on one Maven project (Apicurio Registry,
Discussion #8364). The other projects appear as adoption data points,
configuration values and third-party benchmarks, each labeled with its source,
not as measurements taken here. So the entries do not all sit on the same side of
the line the README's "Scope" section draws for the repository as a whole, which
is that the method is ecosystem-neutral and the tooling is Maven. Of the nine
entries below, six are Maven mechanisms and name
Maven flags (plugin skips, `-T`, Surefire `forkCount`, Surefire retry, the
Central mirror, `mvnd`); two are GitHub Actions mechanisms that do not care what
built the project (cache splitting, path-filter job gating); and one, semantic
affected-module detection, is a technique any build tool with a module graph can
implement, though the instruments for deciding whether it pays are Maven-specific
here. Of the three pitfalls at the end, the cache-key one is a GitHub Actions
failure mode and generalizes by construction, and the other two are
Maven-specific. That the evidence is all Maven limits the evidence, not the
question: a non-Maven reader gets the applicability conditions as they stand, and
has to take Measurements 1 and 2 with an instrument this repository does not
ship.

## Plugin skip techniques (javadoc, source jars, checkstyle in test shards)

**What it does:** skips non-essential Maven plugin executions (javadoc generation,
source-jar packaging, checkstyle) in CI-only invocations that don't need them.

**When it pays:** almost always, for any Maven project running plugins in CI that a
release build needs but a PR test build doesn't. This is the least structurally
sensitive technique in the catalog -- it doesn't depend on module count, test
distribution, or PR mix.

**Structural disqualifiers:** essentially none; the only cost is CI/local config
divergence if the skip flags leak into shared `pom.xml` profiles or
`.mvn/maven.config` instead of staying in workflow-level command-line flags (see the
"CI-only Maven flags" pitfall at the end of this file, carried over from Discussion
#8365).

**Measured evidence (Apicurio Registry, Discussion #8364):** skipping source/javadoc
jars plus equalizing `MAVEN_OPTS` cut the Build Java job by -40% and the non-app unit
shard by -20% (PR #8353). Checkstyle skip in unit shards saved 10-15s x 7 shards
(PR #8341).

**Adoption (Discussion #8365):** 7/7 surveyed projects with this data point (Apicurio,
Quarkus, Debezium, Flink, Artemis, Strimzi, SmallRye) skip javadoc in CI. 6/7 skip
source jars outright; **Artemis** gates source-jar generation to release builds only
instead (per #8365's technique matrix, Strimzi is a plain "N" on source-jar
skipping, not the release-only case -- an earlier draft of this catalog attributed
the release-only gating to the wrong project).

## Build parallelism (`-T` threads)

**What it does:** builds independent Maven modules in parallel threads within one
`mvn` invocation (`-T1C` = one thread per core, `-T0.5C` = half).

**When it pays:** reactors with enough width (independent modules with no
inter-dependency chain forcing serialization) that parallel module builds actually
overlap. Apicurio Registry measured a further -19% on Build Java (v2 to v3, Discussion
#8364) from adding `-T 1C`.

**Structural disqualifiers:**
- **Maven 3.9+ lock contention.** `-T` triggers `maven-resolver-named-locks`
  file-based locking (`MRESOLVER-392`); under parallel threads within one process,
  lock acquisition can deadlock (`Could not acquire lock(s)`). Fix:
  `-Daether.syncContext.named.factory=noop` on CI-only Maven commands (each CI runner
  has its own `.m2/repository`, so the cross-process scenario the locking protects
  against doesn't exist). Apicurio hit this in 2 of 3 runs on PR #8435; the fix is
  PR #8439.
- **Resource-constrained integration tests running alongside the parallel build.**
  Apicurio's Kubernetes operator tests failed under `-T 1C` with
  `ConditionTimeoutException` -- not from shared static test state (the initial,
  *incorrect* hypothesis) but from CPU/memory contention between parallel Quarkus
  augmentation threads and Minikube pods trying to start. Fixed by overriding to
  `-T1` specifically in the operator build path (PR #8448), not by touching test
  code. **Lesson embedded in this disqualifier: verify which failure mode you're
  looking at (resource exhaustion vs. shared state) before refactoring test code to
  fix a parallelism regression** -- misdiagnosing costs a wasted refactor.

**Adoption (Discussion #8365):** 4/4 surveyed with `-T` data use it in the build
step. **Source conflict, flagged rather than silently resolved:** Discussion #8365's
own technique matrix lists Apicurio at `-T0.5C`; the live `.mvn/maven.config` in the
checkout, and this same page's timing citation two paragraphs up (`-T 1C` from
Discussion #8364's v2-to-v3 baseline), both say `-T 1C`. The two Apicurio-internal
sources disagree with each other -- `-T0.5C` may be an earlier setting the survey
captured before a later bump to `-T 1C`, but that's an inference, not a confirmed
timeline. Trust the live `.mvn/maven.config` (`-T 1C`) if you need Apicurio's
current setting; don't restate the `-T0.5C` figure as current without re-checking
the checkout, which is exactly Measurement 2's "sources go stale, measure live"
lesson applied to a different number. Quarkus and SmallRye RM are `-T1C` in both
sources, no conflict there. Surefire `forkCount > 1` is a separate, distinct axis
(see below); most `-T` adopters don't also raise `forkCount`.

## Surefire `forkCount` tuning

**What it does:** runs multiple JVM forks in parallel for test execution within a
single module (distinct from `-T`, which parallelizes across modules).

**When it pays:** test suites where `avg_test_duration x test_count > fork_startup x
forkCount`. Fork startup is roughly 300ms; this only pays off when individual tests
take seconds, not milliseconds. Flink (`forkCount=4` for unit, 2 for integration) and
ZooKeeper (`forkCount=4`) both have second-scale tests.

**Structural disqualifiers:** millisecond-scale unit tests. **Measured evidence
(Apicurio Registry, Tried & Rejected, PR #8414):** raising `forkCount` from 1 to 2 for
the non-app shard made tests **slower by +16% to +33%**, because Apicurio's unit
tests average roughly 1ms each -- fork startup overhead dominates and there's no
parallelism gain to offset it. This is a directly falsified hypothesis, not an
untested guess: measure your own average test duration before touching this knob.

**Adoption (Discussion #8365):** Flink, SmallRye Reactive Messaging (`forkCount=3`),
ZooKeeper (`forkCount=4`) use it; Apicurio, having measured a regression, stays at
the default of 1.

## Semantic affected-module detection (Scalpel / GIB-style tools)

**What it does:** a Maven core extension (or comparable Gradle/Bazel-ported tool)
analyzes the POM dependency graph plus the git diff to skip tests on modules the
extension determines are unaffected by the current changeset. No static
module-to-category mapping; it's derived from actual POM structure at build time.

**When it pays:** reactors where (a) no single hub module dominates the test-file
count (Measurement 1), (b) the hub's dependency closure, including test-scope edges,
is genuinely narrow (Measurement 2), and (c) a meaningful, recurring share of real PRs
touch modules outside that closure (Measurement 3). Quarkus (the tool's origin
project, ~600 modules) is the paradigm case: enough width and enough
independent-module PR traffic that affected-module detection has real modules to
skip. Those three conditions are properties of a module graph, not of Maven, so
they apply unchanged to a Gradle or Bazel port of the technique. The instruments
shipped here for (a) and (b) do not: both read `pom.xml`, and the README's
"Scope" section says what a non-Maven reader would need instead. Condition (c) is
measured from PR diffs and needs nothing from the build.

**Structural disqualifiers, in the order they bite:**
1. **A dominant hub.** If one module holds most of the tests, most PRs will still
   trigger its full suite regardless of skip precision.
2. **Test-scope dependencies binding the hub to "library" modules.** Quarkus
   projects commonly put `@QuarkusTest` integration tests inside the main
   application module, `test`-scope depending on every serde/library module they
   exercise. This is good for developer productivity (fast, embedded, no Docker) but
   it means Scalpel *correctly* marks the hub as affected by any change to those
   libraries -- there's no bug to fix here, it's the graph telling the truth.
3. **Low beneficiary-class PR volume.** Even with a narrow closure, if nobody
   actually opens PRs against the modules outside it, the skip savings never
   materialize in practice.
4. **Shard structure that already includes the full dependency tree per shard.**
   If your unit-test job invocation is `-pl app -am` (build app "and make", i.e.
   its whole upstream tree), the reactor unit shard already includes everything in
   the closure regardless of what the affected-module tool reports -- the shard
   command, not the tool, is the actual bottleneck.

**Measured evidence and full retirement arc:** `case-studies/scalpel-affected-modules.md`.
Summary: 52.5% of sampled Apicurio PRs were hub-affected, the 20% remainder that
triggered unit tests without touching the closure was 100% CI/dependency-bump
changes (0% genuine library-source PRs), and the shadow-mode timing delta (-1.1% to
-3.6%) sat inside runner noise (+/-30s floor). Kept as a low-cost `mode=report`
diagnostic job instead of a blocking skip mechanism.

**Adoption (Discussion #8365):** Scalpel is used by exactly one surveyed project
(Quarkus) as a hard skip mechanism; Apicurio evaluated and downgraded it to
report-only.

## Surefire retry / rerunFailingTestsCount

**What it does:** automatically reruns failed tests up to N times within the same
job before marking the job failed, absorbing test flakiness without a human
re-triggering CI.

**When it pays:** any project with a nonzero flaky-test rate and a team currently
manually re-triggering CI runs to work around it. Structurally insensitive to module
count or dependency shape -- this is a reliability lever, not a speed one.

**Structural disqualifiers:** none identified; the tradeoff is masking flakiness
(rerun success hides a real bug) versus the cost of manual re-triggers. Projects
should still track and eventually fix the underlying flaky tests, not treat retry as
a permanent substitute.

**Measured evidence:** Apicurio adopted `rerunFailingTestsCount=2` (PR #8388,
reliability, no timing signal expected or observed). Strimzi (5x for unit, 2x for
integration) and Infinispan (2x) were the source projects (Discussion #8365 gap
analysis).

## Cache splitting (restore/save separation, e.g. `actions/cache/restore` + `save`)

**What it does:** separates cache restore (every job) from cache save (main-branch
jobs only), preventing PR-branch cache writes from polluting or overwriting the
shared cache.

**When it pays:** projects motivated by one of three problems: (1) cache-poisoning
security risk under `pull_request_target`-triggered workflows (untrusted code can
write to a cache later trusted by privileged jobs), (2) cache storage budget
exhaustion at high PR volume (100+ concurrent PRs each writing their own cache
entry), or (3) meaningful per-PR cache-save time (~30s+) that split restore/save
would eliminate for non-main branches.

**Structural disqualifiers:** **none of the three motivating problems apply below a
certain PR-volume and trigger-type threshold.** Apicurio Registry evaluated this
(PR #8417) at ~20 PRs/window using standard `pull_request` (not
`pull_request_target`) triggers: no security exposure, no budget exhaustion, and the
30s save time not judged worth the added complexity. Additionally, split
restore/save under `-T` parallel threads hit the same Maven 3.9+ lock contention as
above, an implementation cost with no offsetting benefit at this scale. **Closed as
won't-do**, explicitly logged so the idea isn't re-litigated blind.

**Lesson generalized in Discussion #8365's "Cross-Project Technique Adoption" note:**
"Maven cache splitting was motivated by cache poisoning security at 100+ PRs and
10GB budget exhaustion -- neither applies to a project with 20 PRs." Ask what problem
a technique solves and whether you have that problem before implementing it.

**Adoption:** Quarkus and Strimzi use split restore/save; both operate at
significantly higher PR volume and/or `pull_request_target` exposure than Apicurio.

## Maven Central mirror (GCS or equivalent CDN)

**What it does:** points Maven's central repository resolution at a CDN mirror
(e.g. Google's `maven-central.storage-download.googleapis.com`) instead of
`repo.maven.apache.org`, for faster or more reliable artifact downloads.

**When it pays:** projects that adopt the mirror **from day one**, before any Maven
dependency cache exists with the original repository ID baked in. gRPC Java (source
project) reports it as "less flaky than mavenCentral()".

**Structural disqualifiers: adopting mid-flight, with an existing populated cache.**
Maven caches artifact metadata keyed partly by repository ID. Changing the ID from
`central` to a mirror-specific ID (e.g. `google-maven-central`) forces every cached
artifact to be re-verified against the new ID via a fresh HTTP HEAD request --
functionally a full cache invalidation disguised as a config change. **Measured
evidence (Apicurio Registry, PR #8411, Tried & Rejected):** build time went from
3m43s to 13m53s, **+274%**, a direct regression, not a marginal one. Workaround if a
mirror is still wanted: keep `<mirrorOf>central</mirrorOf>` with `<id>central</id>`
to preserve the repository ID, or accept a one-time full cache rebuild.

## Maven Daemon (mvnd)

**What it does:** a persistent background Maven process retaining JVM warmup, JIT
compilation state, and classloader caches across builds, for large local-dev
speedups (10-26x on a warm daemon per the tool's own benchmarks).

**Structural disqualifier that applies to CI unconditionally: CI runners are
ephemeral.** No daemon survives between isolated CI job invocations, so there is no
warm state to benefit from -- cold daemon startup was measured at ~20% slower than
plain `mvn` (Apicurio Registry, PR #8432, Tried & Rejected). This is not a
per-project structural question the way the others are; it's inherent to how
CI runners work, hence "nobody does it" (Discussion #8365 gap analysis) despite the
locally-impressive benchmark. The tool's own co-creator, Peter Palaga, is quoted
agreeing: "I see little potential for mvnd in the area of continuous integration."
Apache Camel Quarkus (1,336 modules) is the flagship *local-dev* user; no CI use is
documented anywhere in the 44-project survey.

## Path-filter-based job/shard gating (the baseline every project already has)

**What it does:** a `dorny/paths-filter`-style Decide step gates entire jobs (not
individual test methods or modules within a job) based on which top-level path
categories a PR's diff touches -- e.g. skip the UI build entirely for a docs-only PR.

**When it pays:** essentially always, and it's the floor every other technique in
this catalog is compared against. It requires no dependency-graph analysis, no
extension, no runtime cost beyond one `git diff` at the start of the workflow.

**Structural disqualifiers:** none as a baseline; the limitation isn't "when does
this fail" but "how much finer-grained can you get before you need Measurement 1-3's
evidence to justify a fancier tool." Apicurio Registry's own retrospective on the
Scalpel evaluation states this plainly: *"Path-filter-based shard skipping in the
Decide job is a simpler, more effective alternative"* to affected-module detection,
for this project's specific structure (dominant hub, narrow beneficiary PR share).
This is not a universal claim that path filters beat affected-module detection
everywhere -- it's the conclusion Measurement 1-3's numbers supported for this repo,
and the reason this playbook opens with "assess first" rather than a technique
ranking.

## Pitfalls that aren't techniques but will burn any of the above

These aren't opt-in optimizations; they're failure modes to check for regardless of
which techniques above you adopt. All sourced from Discussion #8365's "Known Issues
& FAQ" section (Apicurio Registry's own incidents, generalized).

- **Cache key pollution from artifact overlay.** A `setup-java`/`hashFiles` cache key
  computed from `**/pom.xml` can be silently corrupted when a downstream job
  downloads build artifacts containing embedded `pom.xml` copies inside `target/`
  directories (Maven's own `META-INF/maven/**/pom.xml`). The downstream job's cache
  key differs from the upstream job's, fragmenting one cache into two (a large
  correct one, a small incomplete one), and because cache actions typically only
  save on a new key, the fragmentation is self-reinforcing and invisible until a
  later `pom.xml` change invalidates everything and the incomplete cache is all
  that's left. Apicurio's July 2026 CI regression (43m -> 91m, +112%, three days
  sustained) traced to exactly this. **This one is a GitHub Actions failure mode,
  not a Maven one,** so it generalizes by construction to any `hashFiles` glob +
  `download-artifact` combination (Node's `package-lock.json`, Gradle's
  `*.gradle*`, Go's `go.sum`). The mechanism is the cache action's key, and the
  only Maven-specific part is which files happened to be overlaid. The measured
  numbers above are Apicurio's, hence Maven's; the failure mode is not.
- **`-T` parallel builds interleave log output**, silently invalidating any
  log-scraping analysis (warning attribution, dependency-analysis tooling) unless
  the analysis step is explicitly re-run with `-T1`. See
  `case-studies/dependency-analysis-quarkus.md`.
- **CI-only Maven flags belong in workflow YAML, not `.mvn/maven.config` or `pom.xml`
  profiles.** Shared config affects every developer's local build too; a CI-specific
  flag with developer-facing tradeoffs needs explicit team buy-in and documentation,
  not a silent drop into shared config.
