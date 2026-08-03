# Fixture: target-noise

Generated sources under `target/` must never be counted. Three flavours of noise
are present, and all three must be excluded:

1. `svc/target/generated-test-sources/test-annotations/GeneratedTest.java`, the
   usual annotation-processor output.
2. `svc/target/checkout/src/test/java/com/example/CopiedTest.java`, a path that
   contains `src/test/` and would match the counting predicate if the `target`
   prune did not run first. This is the case that proves prune order matters.
3. `target/generated-sources/annotations/RootGenerated.java` at the reactor root,
   which must also not be mistaken for a top-level module directory.

## Expected: `tools/assess-test-weight.sh tests/fixtures/maven/target-noise`

Total test files: 2

| MODULE | FILES |  SHARE |
| ------ | ----: | -----: |
| svc    |     2 | 100.0% |

Hub detection at the default 40% threshold flags `svc` (100.0%). Exit status 0.

If the prune regressed, the total would read 4 or 5 depending on which flavour
leaked, and `target` could appear as a module row.

Full expected stdout is in `expected.txt`, with the absolute fixture path
replaced by `@FIXTURE@`. Test sources are intentionally empty files: the tool
counts files and never reads them.
