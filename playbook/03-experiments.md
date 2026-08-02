# 03 -- Running an Honest CI Experiment

`01-assess-first.md`'s four measurements will disqualify most techniques before you
spend any CI compute. For the ones that survive, or where the measurements are
genuinely ambiguous, this is how to run the experiment itself without fooling
yourself. Sourced from the actual arc of Apicurio Registry's Scalpel evaluation
(Discussion #8364's "Shadow Mode" pattern and its "Scalpel Shadow Group: Evaluated
and Retired" retrospective) -- the full case study is in
`case-studies/scalpel-affected-modules.md`; this page extracts the reusable method.

## Control group, shadow group

Never let an unproven optimization gate PR merges. Run it as a **non-blocking
parallel job** alongside the existing (control) path, in the same CI run, on the same
commit:

```yaml
# Control group -- existing behavior, in the Verification Gate (blocks merge)
unit-tests:
  uses: ./.github/workflows/verify-unit-tests.yaml
  with:
    scalpel-enabled: 'false'

# Shadow group -- experimental behavior, NOT in the Verification Gate
unit-tests-scalpel:
  uses: ./.github/workflows/verify-unit-tests.yaml
  with:
    scalpel-enabled: ${{ needs.decide.outputs.scalpel-enabled }}
```

This costs roughly double the runner-minutes of the technique's own job while the
experiment runs, but it is cheaper than discovering a false negative (a test the
technique skipped that would have caught a real bug) in production. Time-box it: once
you're confident (or have disproven the hypothesis), remove the control group and
either promote the shadow group to the real gate, or delete it. Apicurio's shadow
group ran 17 days from merge to retirement (PR #8442 -- created 2026-07-02, merged
2026-07-15, per `gh pr view 8442` -- merged the shadow infrastructure; the
retirement decision landed 2026-08-01).

## The noise floor: runner variance and fetch-depth bias

Two sources of noise specific to shared-runner CI, both of which will masquerade as
a real effect if you don't account for them:

- **Runner variance.** GitHub Actions (and most shared-runner CI) doesn't guarantee
  consistent hardware or neighbor load between runs. Apicurio's own multi-run timing
  data (`tools/assess-job-timings.sh --runs N`) shows this directly: a job with a
  stddev anywhere close to its mean cannot be judged from a single run pair. The
  Scalpel evaluation's own noise floor was measured at roughly +/-30s on ~40-minute
  total shard times.
- **Fetch-depth / checkout bias.** Shallow vs. full checkouts, and whether a prior
  job's artifacts are already warm in the runner's local disk cache, can shift
  absolute timings between otherwise-identical runs in ways unrelated to the change
  under test. Control for this by comparing control and shadow groups **within the
  same CI run** (same commit, same runner pool, same time-of-day load pattern) rather
  than comparing today's shadow run against last week's control baseline.

## The accuracy metric is primary, not timing

Timing is the number everyone wants to see first, and it's also the number most
likely to mislead with too few samples. Before trusting any timing delta, establish
correctness:

- **False negatives: does the optimization ever pass where the control group
  fails?** This is the metric that actually matters -- a test the technique
  incorrectly skipped is a bug it let through. Apicurio Registry's own
  `scripts/scalpel-accuracy-check.sh` (which remains in the source
  `apicurio-registry` repo; this playbook generalizes the pattern as
  `tools/assess-experiment-accuracy.sh`) is the original this pattern is drawn
  from: it compares shadow-group vs. control-group job
  *conclusions* across historical runs, not just durations, specifically to catch
  this.
- **Noise (control passes, shadow fails):** distinct from a false negative. This is
  the technique introducing its own failures (e.g. reactor build-ordering
  differences under a partial build) rather than missing something the control
  group caught. Still a cost, but a different one -- it costs you re-triggers, not
  correctness.
- **Only once accuracy is established (zero false negatives across a meaningful N)
  does the timing delta become worth discussing.** A technique that saves 10 minutes
  but occasionally lets a real failure through is not a win; it's a regression in
  disguise.

**Worked example, from the Scalpel evaluation (Discussion #8364):** across 8 shadow
runs with both groups, there were 0 false negatives and 2 runs (25%) with
Scalpel-specific noise (attributed to reactor ordering differences, not real test
failures). Accuracy cleared the bar. It was the timing (-1.1% to -3.6%, inside the
+/-30s noise floor) and the PR-mix analysis (`01-assess-first.md`, Measurement 3)
that ultimately failed to justify keeping it as a blocking gate.

The fuller picture, from the shadow group's final window (2026-07-31 to 2026-08-01,
121 shard-level comparisons via `scalpel-accuracy-check.sh`): 0 false negatives held
across the larger sample too, but the noise rate came in at 46%, not 25%. Root-causing
a sample of those noise cases (rather than reporting the percentage and moving on)
found 91% reduced to one mechanism: `skip-tests` mode skipping a module's tests also
skips producing its test-jar, which breaks `test-compile` for every downstream module
that depends on it. A 46% noise rate reads like a broad reliability problem; it was
one fixable bug. Root-cause noise before you report it as a rate -- see
`case-studies/scalpel-affected-modules.md`'s "Full-lifetime noise tally" for the
detail.

## Harvest historical runs before burning new compute

Before scheduling new CI runs specifically to gather experiment data, check whether
the data already exists. If a shadow group has been running for any length of time,
`gh run list` / `gh run view` against the workflow's history gives you N free samples
with zero additional compute cost. This is the pattern behind Apicurio Registry's
own `scripts/scalpel-timing-history.sh` and `scripts/scalpel-accuracy-check.sh`
(both explicitly commented "No new CI compute: reads existing GitHub Actions data
only", both specific to that repo's Scalpel shadow-group job-naming convention, and
both living only in the source `apicurio-registry` repo -- not generalized into this
playbook) and behind this playbook's own `tools/assess-job-timings.sh --runs N`
multi-run mode, which generalizes the timing-history half of the pattern: scan
completed runs first, only trigger new ones if the history is too thin or too old to
answer the question.

**What this playbook generalizes:** both halves of the pattern now have a
generalized tool in this playbook's `tools/`. `tools/assess-job-timings.sh`
generalizes the *timing* half (durations, mean/min/max/stddev across N runs), and
`tools/assess-experiment-accuracy.sh` generalizes the *accuracy* half
(`scalpel-accuracy-check.sh`'s job-conclusion comparison and
false-negative/noise classification). It accepts a pair of control/shadow job-name
patterns as arguments (rather than Scalpel's hardcoded naming convention), so it
works for any control/shadow experiment, not just that repo's shadow group. The
originals remain in the source `apicurio-registry` repo.

## When your own published number fails the audit

Harvesting historical runs is only as honest as what you do with the number once you
have it. Apicurio's own retirement write-up (Discussion #8364) and PR #9131's body
both published "actual compute cost ~4.5h/week (original 84h estimate was 18x
over)." That figure was fact-checked before it went out a second time: someone
compared it against the published write-up it was copied from, it matched, and it
shipped as verified.

The write-up itself was wrong. Its "actual compute cost" was derived from an N=2
clean-run wall-clock timing delta (mean -45s -- the metric used to judge whether the
shadow group delayed a merge), not from a sum of runner-minutes actually consumed.
Those are different metrics: the shadow shards run in parallel off the merge critical
path, so they can cost real compute while adding ~0s to wall-clock time. An N=2
sample also cannot support any weekly claim regardless of which metric it measures.

What caught it: a full-lifetime enumeration of all 1526 PR-triggered `Verify` runs
(2026-07-15 to 2026-08-01), recomputed directly from raw job data --
`completed_at - started_at` summed for every Scalpel-named job across every run, not
a sample and not a re-read of the previously published number. That recomputation
found 254.9 hours of total shadow-group compute, a 99.8h/week average -- roughly 22x
the published 4.5h/week, and close to the original 84h/week estimate the write-up had
called 18x too high. See `case-studies/scalpel-affected-modules.md`'s "Compute cost"
for the corrected figures.

**Lesson:** matching a secondary source is not verification. It only proves that two
copies of the same number agree with each other; it says nothing about whether the
number was right the first time. Recompute headline numbers from the raw population,
every run, not a sample and not an intermediate summary, before publishing them. And
when a published number is refuted, correct it publicly where it was published,
rather than letting the wrong figure stand because the mistake was already out the
door. This playbook's own thesis, "measure from raw data, don't trust a summary,"
applies to the playbook's sources too.

## Kill criteria: decide in advance what "no" looks like

Set these before the experiment starts, not after you've seen results you'd rather
not walk back from:

1. **Structural disqualification found retroactively.** If `01-assess-first.md`'s
   measurements, run properly, show the technique's ceiling is near zero for your
   repo (as Measurement 3 did for Scalpel: 0% genuine beneficiary PRs in the sample),
   that's a kill signal on its own, independent of the shadow group's live results.
2. **Timing delta doesn't clear the noise floor after a meaningful N.** "Meaningful"
   means enough runs that the stddev from `assess-job-timings.sh` is well below the
   claimed delta, not "we ran it twice and it looked faster once."
3. **Nonzero false negatives.** Any confirmed case of the shadow group passing where
   the control group failed is disqualifying on its own; accuracy is not
   negotiable against a timing win.
4. **Maintenance cost exceeds the (already noise-floor-sized) benefit.** A Maven
   core extension with its own version upgrades, edge cases, and failure modes
   (Scalpel needed an upstream contribution, `maveniverse/scalpel#46`, during this
   evaluation) is a standing cost even when it's working correctly. Weigh it against
   whatever margin, if any, survived criteria 1-3.

When a technique is killed, the honest move is what Apicurio did: document the
negative result with its supporting numbers (`case-studies/scalpel-affected-modules.md`),
keep whatever cheap byproduct remains genuinely useful (the `mode=report` diagnostic
job, the upstream fix), and retire the rest. A negative result with measurements is a
useful, citable output of this process -- not a wasted evaluation.
