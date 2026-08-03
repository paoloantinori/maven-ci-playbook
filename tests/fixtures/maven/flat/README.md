# Fixture: flat

Root aggregator plus three sibling modules, each with its own `pom.xml`. The
ordinary layout, and the baseline the other fixtures deviate from.

Also present: `docs/`, a directory with no `pom.xml` at any depth. It must not
produce a row at all, and must not contribute to the total.

## Expected: `tools/assess-test-weight.sh tests/fixtures/maven/flat`

Total test files: 6

| MODULE | FILES | SHARE |
| ------ | ----: | ----: |
| core   |     3 | 50.0% |
| util   |     2 | 33.3% |
| api    |     1 | 16.7% |

Hub detection at the default 40% threshold flags `core` (50.0%). Exit status 0.

Counts are deliberately distinct so the descending sort has no ties: a tie would
make row order depend on `sort`'s last-resort comparison rather than on the tool.

`core/src/main/java/com/example/Core.java` is a main source, not a test source,
and is excluded because its path has no `src/test/` segment.

Full expected stdout is in `expected.txt`, with the absolute fixture path
replaced by `@FIXTURE@`. Test sources are intentionally empty files: the tool
counts files and never reads them.
