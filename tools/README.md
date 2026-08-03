# Tools

Five bash tools implement the four measurements in `playbook/01-assess-first.md`.
Each runs by hand against a repository you already have checked out; none writes
to the repo under assessment except `assess-dependency-closure.sh`, which runs
Maven. See `../SECURITY.md` for the full permissions account.

This file gives, per tool, the measurement it implements, a real invocation, a
real captured output, and the decision the output drives. The captured outputs
are committed under `examples/` and **verified by the test suite**: if a tool's
output drifts from what is shown here, `tests/cases/docs-tool-examples.sh` fails.
The outputs are regenerated from the committed fixtures under
`tests/fixtures/`, with the fixture path shown as `@FIXTURE@` so they diff
cleanly across checkouts.

Every tool also takes `--json`, emitting the same data the human table renders
from (see each tool's `-h`). `assess-test-weight.sh`'s JSON is shown below; the
others follow the same principle.

---

## assess-test-weight.sh. Measurement 1: test-file distribution

**What it measures:** how the reactor's test files are distributed across
top-level modules, and whether one module (a "hub") holds a large enough share
that module-level test skipping has a low ceiling regardless of how precise the
change-detection is.

**Invocation:** `./assess-test-weight.sh <repo-root> [--hub-threshold PCT]`

**Captured output** (`examples/test-weight.flat.txt`, from the `flat` fixture):

```
Module test-file distribution for: @FIXTURE@
Total test files: 6

MODULE                            FILES    SHARE
------------------------------------------------------------
core                                  3    50.0%
util                                  2    33.3%
api                                   1    16.7%

=== Hub detection (threshold: 40%) ===
HUB: core holds 50.0% of test files (> 40% threshold).
  Module-level affected-module detection has a low ceiling: any PR that
  touches core's dependency closure still runs most of the reactor's tests.
```

The 40% default is a heuristic, not a derived constant; the `--sensitivity`
flag shows the flagged set across a threshold ladder so you can see whether a
verdict is the reactor's or the constant's.

**`--json`** (`examples/test-weight.flat.json`):

```json
{"total":6,"hub_threshold":40,"modules":[{"name":"core","files":3,"share":"50.0"}, ...],"hubs":[{"name":"core","share":"50.0"}]}
```

**Decision it drives:** if a hub exists, do not budget for module-level skipping
savings on PRs touching the hub or its closure. Budget for sharding instead.

---

## assess-dependency-closure.sh. Measurement 2: hub dependency closure

**What it measures:** which modules the hub depends on (compile, test, and
transitive scopes separately, with hop counts), and what fraction of the reactor
sits inside the hub's closure. The input Measurement 3 cannot run without.

**Invocation:** `./assess-dependency-closure.sh <repo-root> [--hub MODULE] [--profile SPEC] [--emit-config FILE]`

`--hub` defaults to whatever `assess-test-weight.sh` flagged, so the two
measurements chain. `--emit-config` writes a `assess-pr-mix.sh` config with the
closure's `HUB_CLOSURE_PATTERNS` generated from the measurement, removing the
hand-transcription step that has caused config errors.

**Captured output** (`examples/dependency-closure.flat.txt`, `flat` fixture,
`--hub core`): runs `mvn validate` and `mvn dependency:tree`, reports direct
compile-scope, direct test-scope, and transitive-only members, and the closure
fraction of the reactor. (The `flat` fixture's hub has no dependencies, so the
three member lists are empty; a real reactor fills them.)

**Decision it drives:** whether the hub's closure is narrow enough that
affected-module detection can ever produce a meaningful skip set.

---

## assess-pr-mix.sh. Measurement 3: PR mix vs. real path filters

**What it measures:** what share of your merged PRs actually touch the hub's
closure (HUB_AFFECTED), trigger unit tests but escape the closure (BENEFICIARY),
or are CI/docs-only. The BENEFICIARY share is the real ceiling for any
module-level skipping technique.

**Invocation:** `./assess-pr-mix.sh --repo OWNER/NAME --config <your-config> --since YYYY-MM-DD --limit N`

The config must carry the repo's real path filters copied from its
`dorny/paths-filter` block, not invented defaults. Generate the
`HUB_CLOSURE_PATTERNS` with `assess-dependency-closure.sh --emit-config`.

**Captured output** (`examples/pr-mix.basic.txt`, `pr-mix-basic` fixture):
classifies each sampled PR and prints per-bucket counts plus the BENEFICIARY
share and the drop counts (PRs lost to API failure or empty diffs, which used to
shrink the sample silently).

**Decision it drives:** whether enough of your PR traffic is BENEFICIARY for the
technique to be worth an experiment. A 5% BENEFICIARY share retires the
technique on the spot.

---

## assess-job-timings.sh. Measurement 4: per-job timing variance

**What it measures:** per-job mean/min/max/stddev across N completed CI runs.
A single run's timing is one sample from a noisy distribution; N runs establish
the noise floor a before/after delta has to clear.

**Invocation:** `./assess-job-timings.sh --repo OWNER/NAME --workflow NAME --runs N`

**Captured output** (`examples/job-timings.multi.txt`, `timings-basic` fixture):

```
JOB                                              N      MEAN       MIN       MAX    STDDEV
------------------------------------------------------------------------------------------
Unit Tests / app                                 2    16m30s    15m00s    18m00s     1m30s
Build                                            2     5m30s     5m00s     6m00s     0m30s
```

**Decision it drives:** how many runs a before/after experiment needs for the
delta to be signal rather than noise. See `playbook/03-experiments.md`.

---

## assess-experiment-accuracy.sh. Control-vs-shadow agreement

**What it measures:** whether a shadow group running the candidate technique
agrees with the control group, across paired runs: false-negative rate (shadow
passed where control failed) and noise rate (shadow failed where control
passed).

**Invocation:** `./assess-experiment-accuracy.sh --repo OWNER/NAME --workflow NAME --control-pattern REGEX --shadow-pattern REGEX --runs N`

**Captured output** (`examples/experiment-accuracy.pairing.txt`, `accuracy-pairing`
fixture): per-run pair counts and the aggregate MATCH / FALSE_NEGATIVE / NOISE
tallies with their rates.

**Decision it drives:** whether the technique is safe to graduate from shadow to
the control path. Nonzero false negatives are a kill criterion; a high noise
rate points at a fixable ordering bug rather than a technique failure.
