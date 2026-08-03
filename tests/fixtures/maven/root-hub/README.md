# Fixture: root-hub

The exact shape recorded in `TASK-2`: a reactor root that is itself a module
with 5 test files of its own, plus `app` with 3 and `lib` with 1. True total 9.

This is the fixture the defect was reported against, kept separate from
`root-tests` because the two guard different halves of the same fix.
`root-tests` guards the `src/` double-count regression that the first fix
introduced; this one guards the original finding, and it is the shape where the
consequence is largest: the root holds the plurality of the tests, so leaving it
out does not just drop a row, it hands the hub verdict to the wrong module.

Against the pre-fix implementation (`git archive 759e221^ tools`):

```
Total test files (top-level modules only): 4
app                                   3    75.0%
HUB: app holds 75.0% of test files (> 40% threshold).
```

`app`'s true share is 3/9 = 33.3%, below the default 40% threshold. Measurement
1's hub verdict is the input to most of the decision table in
`playbook/01-assess-first.md`, so a flipped hub call propagates through the
whole assessment.

## Expected: `tools/assess-test-weight.sh tests/fixtures/maven/root-hub`

Total test files: 9

| MODULE   | FILES | SHARE |
| -------- | ----: | ----: |
| `<root>` |     5 | 55.6% |
| app      |     3 | 33.3% |
| lib      |     1 | 11.1% |

Hub detection at the default 40% threshold flags `<root>` (55.6%) and only
`<root>`. Exit status 0.

`src/main/java/com/example/Root.java` is a main source and is excluded: the
root row is scoped to `<repo-root>/src/test`.

Full expected stdout is in `expected.txt`, with the absolute fixture path
replaced by `@FIXTURE@`. Test sources are intentionally empty files: the tool
counts files and never reads them.
