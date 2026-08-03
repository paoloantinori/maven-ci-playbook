# Fixture: kotlin

Kotlin test sources alongside Java ones. `kt-mod` holds two `.kt` tests under
`src/test/kotlin/` plus one `.java` test under `src/test/java/`, so a module's
count has to span both extensions and both source roots.

`kt-mod/src/main/kotlin/com/example/Main.kt` is a main source and must be
excluded: the extension matches, the `src/test/` path segment does not.

## Expected: `tools/assess-test-weight.sh tests/fixtures/maven/kotlin`

Total test files: 4

| MODULE   | FILES | SHARE |
| -------- | ----: | ----: |
| kt-mod   |     3 | 75.0% |
| java-mod |     1 | 25.0% |

Hub detection at the default 40% threshold flags `kt-mod` (75.0%). Exit status 0.

Dropping `.kt` from the counting predicate would leave `kt-mod` at 1 file and
`java-mod` at 1, a 50/50 split with no hub, which is the wrong structural verdict
from the same reactor.

Full expected stdout is in `expected.txt`, with the absolute fixture path
replaced by `@FIXTURE@`. Test sources are intentionally empty files: the tool
counts files and never reads them.
