# Fixture: empty

A structurally valid reactor (root `pom.xml`, one module with its own `pom.xml`
and a main source) that contains no test files at all.

The tool must exit non-zero with its documented message rather than print a table
of zeroes or a `0%` share, because a zero denominator here means "the layout
assumptions did not match", not "this reactor has no tests to skip".

## Expected: `tools/assess-test-weight.sh tests/fixtures/maven/empty`

Exit status 1, nothing on stdout, and this single line on stderr:

```
No test files found under <repo-root>. Check the layout assumptions in this script's header.
```

`expected.txt` holds that stderr line with the absolute fixture path replaced by
`@FIXTURE@`.
