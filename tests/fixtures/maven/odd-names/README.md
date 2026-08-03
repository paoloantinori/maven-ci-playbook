# Fixture: odd-names

Paths containing spaces, at every level the tool walks:

- `my module/`, a top-level module directory whose name contains a space.
- `my module/src/test/java/com/example/My Spaced Test.java`, a test file whose
  name contains spaces.
- `nested cat/deep mod/`, a category directory and a nested module directory that
  both contain spaces, exercising the category roll-up branch as well.

This works today. The fixture locks it in, because unquoted expansion in the
module loop or in the `find` invocations would split these paths and either drop
rows or invent them.

## Expected: `tools/assess-test-weight.sh tests/fixtures/maven/odd-names`

Total test files: 6

| MODULE     | FILES | SHARE |
| ---------- | ----: | ----: |
| my module  |     3 | 50.0% |
| core       |     2 | 33.3% |
| nested cat |     1 | 16.7% |

Hub detection at the default 40% threshold flags `my module` (50.0%). Exit
status 0.

Full expected stdout is in `expected.txt`, with the absolute fixture path
replaced by `@FIXTURE@`. Test sources are intentionally empty files: the tool
counts files and never reads them.
