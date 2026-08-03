# Scenario: pr-mix-all-dropped

Two PRs are listed and `gh pr diff` fails for both with a non-rate-limit error,
so neither is retried and neither can be classified.

## Expected

```
tools/assess-pr-mix.sh --repo owner/name --config "$GH_STUB_DIR/pr-mix.conf" --since 2026-07-01
```

Exit status 0. Both PRs print as `DROPPED(api)`, then:

```
PRs listed:         2
PRs classified:     0
PRs dropped:        2 (100.0% of listed)
  api failure:      2 (gh pr diff failed after retries)
  empty diff:       0 (PR reported no changed files)
No PRs could be classified: all 2 listed PRs were dropped. This is a data-collection
failure, not a finding about the repo -- do not read it as a zero beneficiary share.
```

The last two lines are the whole point of the scenario. A total collection
failure must not render as a beneficiary share of 0%, which would read as a
finding about the repository.
