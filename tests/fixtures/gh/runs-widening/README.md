# Scenario: runs-widening

The scenario that proves `--runs N` means N completed runs. Eight runs, and the
three most recent are all unusable: in progress, queued (`null`), and cancelled.
The five behind them are `success` or `failure`.

```
7001 ""          in progress
7002 null        queued
7003 cancelled
7004 success
7005 failure
7006 success
7007 success
7008 success
```

`gh run list` has no offset flag, so "get more" means re-listing a wider window.
With `--runs 3` the scan lists at `--limit 3`, finds nothing completed, doubles
to `--limit 6`, and has its three (7004, 7005, 7006). Runs 7007 and 7008 are
never fetched: the target was met before the window reached them. They carry
`run-view` files anyway so the scenario can also be driven at `--runs 5`.

This is the one scenario that depends on the stub honouring `--limit`. The real
CLI truncates the listing to the limit, and a stub that ignores it answers a
narrow window with the whole history, which makes every window look wide enough
and hides the widening entirely.

Against the pre-fix implementation (`git archive 987d589^ tools`), which passed
`--runs` straight to `--limit` and filtered afterwards:

```
Scanning last 3 completed runs of workflow 'verify.yaml' in owner/name...
No completed runs found for workflow 'verify.yaml'.
rc=1
```

A request for 3 samples returned 0 from a workflow with 5 completed runs in its
history.

## Expected: timings

```
tools/assess-job-timings.sh --repo owner/name --workflow verify.yaml --runs 3
```

Exit status 0, two `gh run list` calls (`--limit 3` then `--limit 6`), exactly
three `gh run view` calls (7004, 7005, 7006), and the scope block:

```
Runs listed:    6      (most recent of any status)
Runs completed: 3      (success or failure)
Runs sampled:   3      (--runs 3)
```

No shortfall note, because the sample was reached.

| JOB                        | N | MEAN   | MIN    | MAX    | STDDEV |
| -------------------------- | -: | -----: | -----: | -----: | -----: |
| Unit Tests / app           | 3 | 15m00s | 15m00s | 15m00s |  0m00s |
| Unit Tests (Scalpel) / app | 3 |  7m00s |  7m00s |  7m00s |  0m00s |
| Build                      | 3 |  6m00s |  5m00s |  7m00s |  0m49s |

`Build` runs 300s, 360s and 420s, so the mean is exactly 360s and the population
stddev is sqrt(2400) = 48.99s, which rounds to `0m49s`. Every other job is
constant across the three runs, which is what makes a nonzero stddev anywhere
else a real regression rather than a rounding argument.

## Expected: accuracy

```
tools/assess-experiment-accuracy.sh --repo owner/name --workflow verify.yaml \
  --control-pattern 'Unit Tests / ' --shadow-pattern 'Unit Tests \(Scalpel\) / ' --runs 3
```

Exit status 0, the same scope block, and one MATCH pair per run: 3 pairs, 3
MATCH, 0 FALSE_NEGATIVE, 0 NOISE. The two tools share
`tools/lib/gh-runs.sh`, and running both against this scenario is what pins them
to the same sampling rule.
