# Scenario: runs-no-timestamps

One completed run whose every job is unusable for timing: a skipped job carrying
the `0001-01-01T00:00:00Z` sentinel, and a queued job with null timestamps. The
run itself is real, so this is not the same as an empty run list, and neither
tool may report it as a zero.

## Expected

Multi-run timings, exit status 1, stderr
`No jobs with valid timestamps found across 1 runs.`:

```
tools/assess-job-timings.sh --repo owner/name --workflow verify.yaml --runs 5
```

Single-run timings, exit status 0, stdout
`No jobs with valid start/complete timestamps found (all skipped or still running).`:

```
tools/assess-job-timings.sh --repo owner/name --workflow verify.yaml --run 5101
```

The two modes disagree on exit status for the same underlying condition: the
multi-run path treats "no usable timestamps" as a failure, the single-run path as
a normal empty result. Recorded here as observed behaviour, not endorsed. A test
should assert what the tool does today so that changing it is a deliberate act.

Accuracy, exit status 0:

```
tools/assess-experiment-accuracy.sh --repo owner/name --workflow verify.yaml \
  --control-pattern 'Unit Tests / ' --shadow-pattern 'Unit Tests \(Scalpel\) / ' --runs 5
```

Run 5101 reports 0 pairs, aggregate runs sampled 1 with pairs 0 and skipped 1,
rates undefined, followed by the "patterns may not match this workflow's job
names" advice. The accuracy tool ignores timestamps entirely, so what makes this
run empty for it is that the job names match neither pattern.
