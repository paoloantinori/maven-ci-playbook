# Case Study: Dependency-Usage Analysis on a Quarkus Reactor

**Sources:** `Apicurio/apicurio-registry` issues #9134, #9135, #9136 (`gh issue view`,
read directly); `claudedocs/research_depclean_vs_mdp_20260801.md`;
`claudedocs/research_quarkus-aware-dependency-analysis_20260801.md`;
[github.com/paoloantinori/quarkus-extension-analyzer](https://github.com/paoloantinori/quarkus-extension-analyzer),
specifically `docs/M2-VALIDATION.md` and the project README (both read directly, not
paraphrased from a secondary source).

**Lesson up front:** know your analyzer's blind spots before trusting its report.
Every dependency-usage tool in this case study, including the purpose-built one, has
a documented class of things it cannot see. The mismatch between what a tool reports
and what's actually true is not a bug in any single tool; it's structural, and it
recurs across three different tools in this one investigation.

## Act 1: `maven-dependency-plugin:analyze` false positives on Quarkus, and log
interleaving invalidating attribution

A `dependency:analyze` sweep across Apicurio's 67-module `-Dfull` reactor (issue
#9135) flagged roughly 28 "unused declared" third-party dependencies across 13
modules. Two structural obstacles surfaced before the sweep could even run reliably
(issue #9136):

1. **A `maven-plugin`-typed test dependency breaks the reactor build.** `app`'s
   `-Dfull` profile declares a test dependency of type `maven-plugin` on
   `apicurio-registry-maven-plugin`. Maven does not resolve plugin-type dependencies
   from the reactor itself, so `dependency:analyze` (which forks `test-compile`)
   fails at `app` with an unresolvable-dependency error unless the plugin and its
   closure are `install`ed first. Fix: a documented two-step procedure (`install -pl
   app -am` first, then `dependency:analyze` against the full reactor).
2. **`-T 1C` interleaves the log, corrupting per-module attribution.** Apicurio's
   `.mvn/maven.config` sets `-T 1C` globally. Under parallel module builds, each
   module's `dependency:analyze` output writes to the shared console concurrently,
   so a naive log-scrape cannot reliably attribute a given "unused declared" warning
   to the module that produced it. **Any log-scraping analysis on a `-T`-parallel
   Maven build must re-run with `-T1` explicitly** -- this is a general pitfall (also
   listed in `playbook/02-techniques.md`), not specific to dependency analysis.

Once the sweep ran cleanly (serially, on the installed reactor), it surfaced the
expected class of Quarkus false positive: extensions wired at build augmentation
time with zero direct bytecode references. `app`'s 40 "unused declared" entries were
dominated by exactly this (`quarkus-jdbc-*`, `quarkus-undertow`, `quarkus-scheduler`,
`quarkus-opentelemetry`, `quarkus-smallrye-*`). The issue's own follow-up comment
noted `app` was "not actionable with this tool" for that reason and should be
treated as out of scope for the direct-dependency cleanup that issue #9135 was
otherwise pursuing.

**Also found: 31 modules relying on undeclared transitive `io.apicurio` artifacts**
(issue #9134) -- all `schema-util-*` modules use `apicurio-registry-common` without
declaring it, several serde modules use `serde-common`/`schema-resolver` undeclared,
and so on. This is a build-robustness risk (a future pom refactor could silently
break ~31 modules that currently compile by accident), separate from the "unused
declared" cleanup, and mechanical/low-risk to fix by declaring the direct
dependencies explicitly.

**Source-internal conflict, surfaced rather than resolved:** issue #9134's own title
says "24 modules rely on transitive resolution"; its body enumerates the finding as
"~31 modules." Both numbers come from the same issue, read directly (`gh issue
view 9134`); nothing in this case study's other sources resolves which one is
correct, or whether they're counting different things (e.g. a stricter vs. looser
definition of "relies on transitive resolution"). Recorded here rather than
silently picking one.

## Act 2: DepClean as an alternative, evaluated against the same reactor

[DepClean](https://github.com/ASSERT-KTH/depclean) (`se.kth.castor:depclean-maven-plugin`
2.1.0) was evaluated (issue #9136 comment; full data in
`claudedocs/research_depclean_vs_mdp_20260801.md`) as a possible replacement or
complement to `maven-dependency-plugin:analyze`, run report-only (no pom mutation)
across 32 of the reactor's 67 modules (the run did not finish; DepClean's own runtime
is the reason, see below).

**What DepClean got right that `dependency:analyze` didn't:**
- Matched every true positive `dependency:analyze` found in the sampled modules.
- Avoided two documented false-positive classes without needing a suppression
  entry: the `schema-util-common` reflection/SPI case (6 artifacts flagged unused
  by `dependency:analyze` despite being registered on Jackson's `ObjectMapper` or
  loaded via SPI, invisible to bytecode analysis: three `jackson-datatype-*`
  modules -- `jsr310`, `jdk8`, `json-org` -- plus `jackson-module-parameter-names`,
  `snakeyaml`, and `org.json:json`) and the `java-sdk`/`v2-java-sdk` kiota-adapter
  case (confirmed intentional "batteries-included" defaults per issue #9135).
- Added an entirely new signal `dependency:analyze` structurally cannot produce:
  unused-*transitive* and unused-*inherited* dependency bloat (281 findings across
  the 32 sampled modules, though most trace back to a handful of Quarkus
  provided-scope root causes rather than being independent findings -- see below).

**The correction to the "app is Quarkus, the other ~60 modules aren't" premise:**
DepClean's own run disproved this. At least three non-`app` modules
(`config-definitions`, `common`, `config-index`) declare `provided`-scope Quarkus
extensions and reproduce the identical build-augmentation false-positive class
documented for `app` (`config-definitions` alone produced 98 potentially-unused-
transitive findings fanning out from one `provided`-scope `quarkus-undertow`
declaration). **The right split is `provided` scope, not module identity** --
running with `-DignoreScopes=provided` fixes the false-positive class on any module,
not just the ones that happen to be named after Quarkus.

**Why DepClean isn't a wholesale replacement:** it cannot report used-but-undeclared
dependencies at all (the Act 1 issue #9134 finding), so it cannot replace `analyze`
for that purpose. And its runtime is prohibitive for PR-gating: the full 67-module
reactor was covered by `dependency:analyze` across two partial serial runs, not one
combined timed run, so there's no single "whole reactor" wall-clock figure to quote
-- but the shape of the runtime gap is clear from the piece that *was* timed as one
run: `serial3.log` covers the 26 modules downstream of `app` and finished in 2:33,
well under 2.5 minutes, for that segment alone. DepClean, over the same reactor,
took **over 4.5 hours to cover less than half of it** (32 of 67 modules) and had not
yet reached `app`, the single module most likely to be slowest. Even without a
combined full-reactor number for `dependency:analyze`, a 26-module segment finishing
in under three minutes against a 32-module DepClean run still running after 4.5
hours is a two-to-three order of magnitude gap, not a marginal one.
**Recommendation reached: keep `analyze` as the fast, PR-blocking check; add DepClean
as a separate slow/nightly job for the transitive-bloat signal specifically, run
with `-DignoreScopes=provided` from the start.**

## Act 3: the purpose-built analyzer, and its own validated blind spots

Neither tool above understands Quarkus's actual extension-wiring mechanism:
extensions can be genuinely load-bearing via build-time augmentation
(`quarkus-jdbc-postgresql` selected by runtime config, `quarkus-smallrye-health`
wired by convention) while having zero bytecode references in application code --
both tools are bytecode-based by construction, so this entire class of extension is
structurally invisible to them (`claudedocs/research_quarkus-aware-dependency-analysis_20260801.md`
confirms no Maven tool, and no upstream Quarkus feature, addresses this; the
Gradle-only `dependency-analysis-gradle-plugin` from autonomousapps handles an
analogous problem but has no Maven port).

[quarkus-extension-analyzer](https://github.com/paoloantinori/quarkus-extension-analyzer)
was built to close this gap, classifying each declared Quarkus extension as used or
suspect via three combined signals: config-root match (a key from the extension's
config schema appears in `application.properties`/yaml), bytecode reference
(Jandex), and capability-required-by-another-used-extension (from the Quarkus
bootstrap `ApplicationModel`).

**Validated numbers, read directly from `docs/M2-VALIDATION.md`, against
`io.apicurio:apicurio-registry-app:3.3.2-SNAPSHOT` (24 directly declared
extensions):**

| Stage | Suspect count | What changed |
|-------|---------------|--------------|
| M1 (config signal only) | 13 | Baseline: config-root matching alone |
| M2 (config + bytecode + capability, three signals) | **7** | 6 of M1's 13 resolved: `quarkus-jackson` via bytecode; `quarkus-resteasy-client`, `quarkus-smallrye-context-propagation`, `quarkus-smallrye-health`, `quarkus-undertow`, `quarkus-vertx` via capability edges from other used extensions |
| TASK-5 addendum (+ transitive-API bytecode signal) | **6** | `quarkus-kubernetes-client` resolved via `io.fabric8:kubernetes-client-api` transitive attribution |

The three-signal design took the suspect count from 13/24 to 7/24 "with zero false
'used' downgrades of the M1 results" (verified conclusion #1 in M2-VALIDATION.md),
then to 6/24 after the addendum.

**Its own documented blind spot, found and explained rather than papered over:**
`quarkus-kubernetes-client` initially stayed suspect through M2 despite the registry's
KubernetesOps storage variant genuinely using it, because application bytecode
references the Fabric8 *library* classes (correctly attributed as a used plain jar)
while the *extension* itself only contributes a managed-client bean and config
wiring -- no signal existing at M2 could see that distinction. It took a dedicated
fourth signal (transitive-API bytecode attribution, TASK-5) to resolve it, and even
that signal's first implementation had its own bug (using every extension in the
resolved model as an attribution root instead of only declared extensions, which
made every nested-transitive jar look "shared" and therefore never exclusively
attributable to anything) -- found via a `-Dqea.debugAttribution=true` trace after
two other hypotheses were proposed and refuted.

**A documented case where the tool's own prediction was wrong, called out rather
than quietly dropped:** the M1 evidence document predicted (explicitly flagged as
unverified at the time) that the bytecode signal would resolve
`apicurio-registry-config-index` as used. It did not -- the app compiles against no
class from that jar -- and M2-VALIDATION.md records the wrong prediction alongside
the correct outcome rather than silently updating the earlier claim.

**Payoff for Apicurio specifically, stated plainly in the research notes rather than
oversold:** even a perfect Quarkus-aware analyzer would conclude that most of `app`'s
extensions are used, because they're intentionally selected by runtime config (all
four JDBC drivers ship because `APICURIO_STORAGE_SQL_KIND` picks one at runtime) --
so the tool cleans up the *report* (removes false "unused" noise, per issue #9135's
ignore-list workaround, which this tool automates), it does not shrink the actual
dependency closure. The remaining suspects genuinely need human triage; "suspect"
means "no signal fired," not "safe to remove," and the tool's own documentation says
so.

## Note on two numbers that measure different things

Two headline figures from this arc are easy to conflate, and an early framing of
this case study did exactly that. They are both real, from different sources,
measuring different questions:

- **~40 false positives** is what `maven-dependency-plugin:analyze` reported as
  "unused declared" on the registry's Quarkus `app` module (source: the
  quarkus-extension-analyzer README's Origin section, describing the sweep that
  motivated the tool). It measures the standard tool's blindness.
- **13 to 7 to 6 suspects** is the purpose-built analyzer's own progression on
  the same module (source: `docs/M2-VALIDATION.md`): 13 suspects with the config
  signal alone, 7 after the three-signal pass, 6 after the transitive-API
  addendum. It measures how far layered evidence can shrink the honest residue.

The compressed framing "40 false positives resolved to 6 suspects" mixes the two
metrics into one sentence; the numbers above are the ones verified against their
sources, and the lesson survives either framing: the standard tool's report was
almost entirely noise on this module, and evidence-layering reduced the open
questions to a short, human-triageable list.
