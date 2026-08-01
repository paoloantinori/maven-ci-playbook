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

## How to use this

1. **Start with `playbook/01-assess-first.md`.** Run the three tools in `tools/`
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
4. **Read the case studies** (`case-studies/`) for the full arc of two real
   evaluations, including the parts that didn't work: the Scalpel affected-module
   retirement, and a three-act dependency-usage-analysis investigation on a Quarkus
   reactor (`maven-dependency-plugin:analyze`, then DepClean, then a purpose-built
   Quarkus-aware analyzer -- each with its own documented blind spots).
5. **Use `skills/ci-assessment/`** if you're running this playbook's method inside
   an AI coding agent (Claude Code or similar): it's a packaged workflow that runs
   the three tools, interprets the results per `01-assess-first.md`, and produces a
   recommendation report with an explicit DISQUALIFIED/WORTH-AN-EXPERIMENT/ADOPT-
   DIRECTLY verdict per technique.

## Structure

```
playbook/
  01-assess-first.md      The four measurements: why, how, what decision each drives
  02-techniques.md        Technique catalog with applicability conditions
  03-experiments.md       How to run an honest CI experiment
case-studies/
  scalpel-affected-modules.md      Full arc: hypothesis -> shadow group -> retirement
  dependency-analysis-quarkus.md   Three tools, three sets of blind spots
tools/
  assess-test-weight.sh    Per-module test-file distribution, hub detection
  assess-pr-mix.sh         PR classification against your repo's real path filters
  assess-job-timings.sh    Per-job CI timing, single-run and multi-run-with-variance
  pr-mix-config.example.conf   Example config (Apicurio's real path filters)
skills/
  ci-assessment/           Claude Code skill: run the method, produce a report
backlog/                   Task tracking (Backlog.md), definition-of-done wired to
                            /simplify + /code-review
```

## Origin

Everything in this playbook is sourced from real measurements taken on Apicurio
Registry's CI, mostly documented in two GitHub Discussions on that repository:

- [Discussion #8364 -- CI Build Optimization: Timing Baselines and Measured Impact](https://github.com/Apicurio/apicurio-registry/discussions/8364):
  the actual before/after timing data (59m55s down to 43m59s across four waves of
  optimizations, then a regression back up to 91m05s from a cache-key pollution bug,
  then the Scalpel shadow-group evaluation and retirement), plus a running "Tried &
  Rejected" list with evidence for each rejected technique.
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
