# Scenario: runs-empty

`gh run list` returns `[]`. Shared by both run-scanning tools.

## Expected

```
tools/assess-job-timings.sh --repo owner/name --workflow verify.yaml --runs 5
tools/assess-experiment-accuracy.sh --repo owner/name --workflow verify.yaml \
  --control-pattern 'Unit Tests / ' --shadow-pattern 'Unit Tests \(Scalpel\) / ' --runs 5
```

Both exit 1 with `No completed runs found for workflow 'verify.yaml'.` on stderr,
after printing their "Scanning for the 5 most recent completed runs" banner on
stdout (the accuracy tool also echoes the two patterns it was given). Neither
prints a scope block, because there is nothing to scope.
