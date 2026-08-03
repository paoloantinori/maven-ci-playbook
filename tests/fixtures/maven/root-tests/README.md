# Fixture: root-tests

The reactor root is itself a module: it has `src/test/**` of its own alongside
two child modules. Most Maven roots are pure aggregators, which is why this case
was silently dropped by `assess-test-weight.sh` until it was fixed (TASK-2).

This fixture is a regression guard, not a coverage nicety. Without the `<root>`
row the total would be 3 instead of 6, so every other module's share would
double: `module-a` would read 66.7% and be flagged as a hub, `module-b` 33.3%.
A short denominator does not just drop a row, it flips the hub verdict.

It guards a second rule at the same time. `src/test/resources/fixture-project/pom.xml`
is the maven-plugin-testing-harness convention of keeping fixture POMs inside the
test resources. That POM makes `src/` look like a category directory (it has a
`pom.xml` two levels down and none of its own), so unless `src` is skipped in the
top-level module loop, the root's own tests are counted a second time under a
bogus `src` row. Verified by running the tool with only that skip removed:

```
Total test files: 9
src                                   3    33.3%
<root>                                3    33.3%
module-a                              2    22.2%
module-b                              1    11.1%
```

The double count does not merely add a row: it pushes every share below the 40%
threshold, so the hub section prints nothing at all.

## Expected: `tools/assess-test-weight.sh tests/fixtures/maven/root-tests`

Total test files: 6

| MODULE   | FILES | SHARE |
| -------- | ----: | ----: |
| `<root>` |     3 | 50.0% |
| module-a |     2 | 33.3% |
| module-b |     1 | 16.7% |

Hub detection at the default 40% threshold flags `<root>` (50.0%). Exit status 0.

The root row is scoped to `<repo-root>/src/test` only. If it were ever changed to
a recursive walk it would re-count both child modules and the total would read 9.

Full expected stdout is in `expected.txt`, with the absolute fixture path
replaced by `@FIXTURE@`. Test sources are intentionally empty files: the tool
counts files and never reads them.
