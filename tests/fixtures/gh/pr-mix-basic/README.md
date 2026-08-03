# Scenario: pr-mix-basic

Eight canned PRs for `tools/assess-pr-mix.sh`, one per outcome the tool can
produce, including the two that are absences of data rather than PR classes.

| PR   | canned response                              | expected class |
| ---- | -------------------------------------------- | -------------- |
| 101  | `app/` sources                               | HUB_AFFECTED   |
| 102  | `serdes/` sources (java, outside hub closure) | BENEFICIARY    |
| 103  | `.github/workflows/verify.yaml` only          | CI_ONLY        |
| 104  | markdown only                                 | NO_UNIT        |
| 105  | empty `.out` file                             | EMPTY_DIFF     |
| 106  | `.err`, not a rate limit                      | DROPPED(api)   |
| 107  | `.seq/` of three rate-limit errors            | DROPPED(api)   |
| 108  | `.seq/` of one rate-limit error then a diff   | HUB_AFFECTED   |

106 is the case that must not be retried: its stderr does not match the tool's
rate-limit regex, so exactly one `gh pr diff` call is expected. 107 and 108 are
the retry path, and 105 is the distinction the tool exists to preserve, an empty
diff counted separately from an API failure rather than folded into it.

The dropped share is 3 of 8, which is 37.5%, deliberately above the tool's 10%
warning threshold, so the run also exercises the warning printed alongside the
beneficiary figure.

## Expected

```
tools/assess-pr-mix.sh --repo owner/name --config "$GH_STUB_DIR/pr-mix.conf" --since 2026-07-01
```

Exit status 0. Full stdout is in `expected-pr-mix.txt`. The summary numbers are:

- PRs listed 8, classified 5, dropped 3 (37.5%): 2 api failures, 1 empty diff
- triggers unit tests 4 (80.0%): hub-affected 2 (40.0%), beneficiary 1 (20.0%),
  ci-only 1 (20.0%)
- no unit trigger 1 (20.0%)
- beneficiary share of classified 20.0%

The one-decimal percentages and the per-class shares arrived with TASK-6, which
replaced the truncating bash integer division in the summary with awk. The
golden was regenerated for that change, and the regeneration was checked the way
the section below requires: every PR's class and every integer count is
byte-identical to the previous golden, and only the percentage formatting moved.

`--since` has to be passed explicitly. Its default is "14 days ago", which would
put a moving date in the header line and in the `gh pr list --search` argument.

`expected-calls.txt` is the matching `$GH_STUB_LOG` (named `.txt` because the
repository's `.gitignore` excludes `*.log`, which would silently leave this
golden out of the commit): 11 `gh pr diff` calls across
the 8 PRs (6 first attempts, 3 for PR 107, 2 for PR 108) and 3 sleeps totalling
20 seconds (5 and 10 for PR 107, 5 for PR 108, and nothing after a final
attempt). The sleeps are recorded rather than served, so the run takes about
0.15s instead of 20s. See `tests/stubs/sleep`.
