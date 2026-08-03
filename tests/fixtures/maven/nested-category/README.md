# Fixture: nested-category

`serdes/` is a pure category directory: it has no `pom.xml` of its own, and its
modules sit TWO levels below it at `serdes/kafka/avro-serde/pom.xml`. This is the
shape that produced the first of the two bugs recorded in the tooling note of
`playbook/01-assess-first.md`, Measurement 1: a depth-capped category-detection
glob dropped the category entirely, so there was no row for it at all rather than
a low one, and the reactor total was short by its test files.

It also covers the second bug from the same note. Category detection uses
`find ... -print -quit` rather than `find | grep -q .`, which under the script's
`set -o pipefail` returns false even when a match exists (`grep -q` exits on the
first match, `find` takes SIGPIPE, `pipefail` reports the failure). Either bug
makes `serdes` disappear from the output below.

## Expected: `tools/assess-test-weight.sh tests/fixtures/maven/nested-category`

Total test files: 8

| MODULE | FILES | SHARE |
| ------ | ----: | ----: |
| app    |     5 | 62.5% |
| serdes |     3 | 37.5% |

Hub detection at the default 40% threshold flags `app` (62.5%) and only `app`.
Exit status 0.

The `serdes` row is the roll-up of its two nested modules (`avro-serde` 2 files,
`json-serde` 1), reported under the category name rather than fragmented into one
row per nested module. With the category dropped, the total reads 5, `app` reads
100.0%, and `serdes` is absent.

Full expected stdout is in `expected.txt`, with the absolute fixture path
replaced by `@FIXTURE@`. Test sources are intentionally empty files: the tool
counts files and never reads them.
