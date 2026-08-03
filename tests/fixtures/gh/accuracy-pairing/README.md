# Scenario: accuracy-pairing

Job data for `tools/assess-experiment-accuracy.sh`, whose whole difficulty is
pairing a control job with its shadow job by name within a run. Every pairing
outcome appears at least once.

Run 6001, the clean case:

- `Unit Tests / app (1)` + `Unit Tests (Scalpel) / app (1)`, both success: MATCH
- `Unit Tests / app (2)` + `Unit Tests (Scalpel) / app (2)`, both failure: MATCH
- `Build`, matching neither pattern: ignored
- `Integration Unit Tests / app (1)`, where the control pattern matches but not
  at position 0: ignored, because a mid-string strip would produce a degenerate
  join key silently

Run 6002, the interesting conclusions:

- `core`: control failure, shadow success: FALSE_NEGATIVE
- `util`: control success, shadow failure: NOISE
- `lonely` (control only) and `orphan` (shadow only): unpaired
- `skippy` (control skipped), `cancel` (both cancelled), `nullish` (control
  conclusion null): excluded, so their partners end up unpaired

Run 6003, the collision cases:

- `dup`: two control jobs reduce to the same key with conflicting conclusions,
  so the pair is dropped with a warning rather than letting the second write
  clobber the first (which could flip a FALSE_NEGATIVE into a MATCH)
- `same`: two control jobs reduce to the same key with the same conclusion, which
  is harmless and must not warn

Run 6004 is in progress (`"conclusion": ""`) and is never scanned. Run 6005 is
listed but has no `run-view/6005.json`, so `gh` fails for it and it is reported
as scanned with no pairs, not silently dropped from the denominator.

## Expected: disjoint patterns

```
tools/assess-experiment-accuracy.sh --repo owner/name --workflow verify.yaml \
  --control-pattern 'Unit Tests / ' --shadow-pattern 'Unit Tests \(Scalpel\) / ' --runs 5
```

Exit status 0. Full stdout in `expected-accuracy.txt`. Runs listed 5, runs
completed 4, runs sampled 4 (run 6004 is in progress and never scanned). Then one
invariant warning (the `dup` collision), then:

| RUN  | PAIRS | MATCH | FALSE_NEG | NOISE |
| ---- | ----: | ----: | --------: | ----: |
| 6001 |     2 |     2 |         0 |     0 |
| 6002 |     2 |     0 |         1 |     1 |
| 6003 |     1 |     1 |         0 |     0 |
| 6005 |     0 | (no control/shadow pairs detected) | | |

Aggregate: runs sampled 4, with pairs 3, skipped 1, total pairs 5, MATCH 3,
FALSE_NEGATIVE 1, NOISE 1, both rates 20.0%.

## Expected: overlapping patterns, same data

The same files also cover the pattern-overlap invariant. Dropping the ` / ` from
both patterns makes the control pattern a prefix of every shadow job name:

```
tools/assess-experiment-accuracy.sh --repo owner/name --workflow verify.yaml \
  --control-pattern 'Unit Tests' --shadow-pattern 'Unit Tests \(Scalpel\)' --runs 5
```

Exit status 0, 10 invariant warnings (9 double-matched jobs plus the `dup`
collision), 0 pairs in every run, and the closing "No control/shadow pairs
detected across any run" advice. Every shadow job is skipped rather than filed
under whichever pattern matched first, which is the point: an accuracy tool that
guesses here reports a confident, wrong agreement rate.
