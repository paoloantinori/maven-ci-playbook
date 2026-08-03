# Scenario: timings-basic

Run and job data for `tools/assess-job-timings.sh` in both of its modes.

`run-list.json` mixes the run states the tool has to filter: `success` and
`failure` are the only two it scans, and the list also holds an in-progress run
(`"conclusion": ""`), a `cancelled` run, and a queued one (`"conclusion": null`).
Run 5006 is listed as `success` but has no `run-view/5006.json`, which makes the
stub exit 1 the way the real CLI does for an unreadable run. So six listed runs
become three scanned and two with data.

`run-view/5001.json` carries one job per timestamp shape:

| job               | timestamps                     | counted |
| ----------------- | ------------------------------ | ------- |
| Build             | valid, 5m                      | yes     |
| Unit Tests / app  | valid, 15m                     | yes     |
| Cancelled Job     | valid, 1m, conclusion cancelled | yes     |
| Skipped Job       | `0001-01-01T00:00:00Z` sentinel | no      |
| Queued Job        | both null                       | no      |
| Half Null Job     | started set, completed null     | no      |
| Zero Duration Job | valid but identical             | no      |

A cancelled job with real timestamps is counted, because it did consume that
wall-clock time. A skipped or queued job is not: a skipped job is not a fast job.

## Expected

Single run, exit status 0, full stdout in `expected-single-run.txt`:

```
tools/assess-job-timings.sh --repo owner/name --workflow verify.yaml --run 5001
```

Three jobs, sorted longest first: Unit Tests / app 15m00s success, Build 5m00s
success, Cancelled Job 1m00s cancelled. Sum 21m00s.

Multi-run, exit status 0, full stdout in `expected-multi-run.txt`:

```
tools/assess-job-timings.sh --repo owner/name --workflow verify.yaml --runs 6
```

Runs listed 6, runs completed 3, runs sampled 3. The gap between listed and
completed is the point of this scenario: `--runs N` means N completed runs, so
the tool widens its listing window looking for more. The stub ignores `--limit`
and serves the whole scenario every time, which is exactly a repository whose
history is exhausted: the second, wider listing returns the same 6 runs, the
tool concludes it cannot reach 6 completed ones, and says so instead of
reporting 3 as though 3 were what was asked for.

| JOB              | N | MEAN   | MIN    | MAX    | STDDEV |
| ---------------- | -: | -----: | -----: | -----: | -----: |
| Unit Tests / app | 2 | 16m30s | 15m00s | 18m00s |  1m30s |
| Build            | 2 |  5m30s |  5m00s |  6m00s |  0m30s |
| Failing Job      | 1 |  2m00s |  2m00s |  2m00s |  0m00s |
| Cancelled Job    | 1 |  1m00s |  1m00s |  1m00s |  0m00s |

The durations are round numbers so the statistics can be checked by hand: Build
is 300s and 360s, so mean 330s and population stddev exactly 30s, which is the
noise floor the Scalpel case study's N=1 timing table disappeared into.

## Branch filtering

`run-list.branch-main.json` lists run 5001 alone, so adding `--branch main` to
the multi-run command reports listed 1, completed 1, sampled 1, and every job's
N drops to 1. Any other branch name has no file and falls back to
`run-list.json`, which is the same 6 runs: the stub does not pretend to filter,
it serves whatever the scenario author wrote down for that branch.
