# tests/

Fixtures, stubs and a regression suite for the tools in `tools/`. Every case
here exists because a defect was found by running a tool against a constructed
input and reading its output, and none of them would have been caught by a check
that only reads exit status.

```
tests/
  run-tests.sh               the runner: executes every case, aggregates
  cases/<name>.sh            one executable case per defect or golden set
  lib/assert.sh              the whole framework: run(), the asserts, the plan
  lib/gh-stub.sh             sourceable helper: puts the stubs on PATH
  fixtures/maven/<layout>/   synthetic Maven reactors for assess-test-weight.sh
  fixtures/gh/<scenario>/    canned gh responses for the three gh-driven tools
  stubs/gh                   dispatches on the gh subcommand, replays files
  stubs/sleep                instant sleep, so retry backoffs cost no wall clock
```

## Running the suite

```
./tests/run-tests.sh                 every case
./tests/run-tests.sh test-weight     every case whose name contains that
./tests/run-tests.sh --list          the case names
```

Exit status is 0 when every case passed or skipped, 1 otherwise. Each case prints
one `ok`/`not ok` line per assertion and a TAP plan, so a failure names the
assertion rather than the file, and a failed assertion prints the diff or the
missing substring next to it.

The runner reads only each case's exit status: 0 passed, 77 skipped, anything
else failed. A case file is therefore also runnable on its own
(`bash tests/cases/test-weight-goldens.sh`), which is what you want when you are
iterating on one.

A skip is a case that could not be evaluated here, printed with its reason and
counted separately. It is never a pass. `test-weight-numeric-locale` is the one
that skips in practice: it needs a comma-decimal locale installed and an `awk`
that honours it, and it says which of the two was missing rather than passing on
a probe that never fired.

## Proving a case is load-bearing

A regression test that passes against the implementation it was written to catch
is not evidence of anything. `TOOLS_DIR` selects the implementation under test,
so the same case file can be run against an older checkout:

```
git archive 0c7231c^ tools | tar -x -C /tmp/prefix
TOOLS_DIR=/tmp/prefix/tools ./tests/run-tests.sh test-weight-unknown-flag
```

Every case here was checked that way before it was accepted, and each case file
names the commit its defect was fixed in and quotes the pre-fix output in its
header comment. When you add a case, do the same: if it cannot be made to fail
against something, say so in the header and explain what it is guarding instead.

Three of the Maven fixtures are exactly that second kind. `target-noise`,
`odd-names` and `kotlin` were already correct when they landed, they pass against
every pre-fix tree, and they are here to keep behaviour that would be easy to
break in passing.

## Writing a case

```bash
#!/usr/bin/env bash
# What defect this covers, which commit fixed it, and what the pre-fix output
# was. That header is the case's justification and is not optional.

# shellcheck source=../lib/assert.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"

run "$TOOLS_DIR/assess-test-weight.sh" "$MAVEN_FIXTURES/flat"
assert_status 0 "flat exits 0"
assert_contains "$RUN_OUT" "HUB: core" "core is flagged as the hub"
```

`run` captures `RUN_STATUS`, `RUN_OUT`, `RUN_ERR` and the files they were read
from, and never aborts the case, so every assertion in a file is evaluated even
after one fails. Sourcing `assert.sh` installs the exit trap that prints the plan
and turns a failed assertion into a non-zero exit; there is nothing to register
and no teardown to write. `$TEST_TMP` is a scratch directory removed when the
case exits, including one left unreadable on purpose.

Available: `assert_status`, `assert_status_nonzero`, `assert_eq`,
`assert_contains`, `assert_not_contains`, `assert_matches`, `assert_empty`,
`assert_not_exists`, `assert_golden`, `skip_all`.

Assert on output content, not on exit status alone. Several of the defects
recorded here exited non-zero both before and after their fix, and the only thing
that distinguished a useful diagnostic from a raw shell trace was what got
printed.

Every fixture and scenario directory carries a `README.md` stating what it
covers and what the tool is expected to print, plus, where the output is long, a
golden file. Nothing is generated at test time, so a failing case can be
inspected and re-run by hand.

Requires only what the repository already required: bash, gh (stubbed here, so
never actually invoked), jq, python3.

## Maven fixtures

```
./tools/assess-test-weight.sh tests/fixtures/maven/flat
```

Expected counts are in each fixture's `README.md`; the full expected stdout is in
its `expected.txt`, with the absolute path of the fixture replaced by the literal
`@FIXTURE@` (the tool echoes its resolved repo root, which is machine specific).
To compare:

```
abs="$(pwd)"; f=flat
./tools/assess-test-weight.sh "tests/fixtures/maven/$f" \
  | sed "s|$abs/tests/fixtures/maven/$f|@FIXTURE@|g" \
  | diff -u "tests/fixtures/maven/$f/expected.txt" -
```

`tests/fixtures/maven/empty/expected.txt` holds stderr rather than stdout: that
fixture must exit 1.

Test sources are intentionally empty files. The tool counts files matching
`*.java` and `*.kt` under a `src/test/` path and never reads them, so contents
would be noise. `pom.xml` files are stubs for the same reason: presence is all
that is tested, nothing parses them.

## gh scenarios

```
. tests/lib/gh-stub.sh
gh_stub_activate pr-mix-basic
./tools/assess-pr-mix.sh --repo owner/name --config "$GH_STUB_DIR/pr-mix.conf" --since 2026-07-01
gh_stub_deactivate
```

`gh_stub_activate` prepends `tests/stubs` to PATH, points `GH_STUB_DIR` at the
named scenario, and allocates a private `GH_STUB_STATE` directory so scenarios
with per-attempt responses start from attempt 1 on every run. It then checks that
`gh` really resolves to the stub, because the failure mode otherwise is silent:
the real `gh pr list --search` against a nonexistent repository answers with an
empty list and exit 0, which reads as a legitimate empty result.

`gh_stub_deactivate` deletes that state and restores PATH. Both are required:
leaving state behind makes the next run of a retry scenario resume mid-sequence.

`$GH_STUB_LOG` collects one line per stubbed call, including the durations the
tool asked `sleep` for, so a test can assert a retry schedule without waiting for
it. Any test that pins wall-clock behaviour instead should set
`TEST_STUB_REAL_SLEEP=1` and pay the seconds.

Repository and workflow arguments are ignored by the stub. Two flags are not:

- `--branch B` prefers `run-list.branch-B.json` when that file exists.
- `--limit N` truncates the listed array to its first N entries, the way the real
  CLI does. A scan that widens its listing window to reach a target sample size
  is only testable against a stub that answers a narrow window narrowly; one that
  served the whole history regardless would make every window look wide enough
  and hide the widening entirely. `fixtures/gh/runs-widening` is the scenario
  that depends on it.

Pass whatever the tool requires; `owner/name` and `verify.yaml` are used
throughout.

A listing scenario can also fail. When `pr-list.json` or `run-list.json` is
absent and a sibling `.err` file is present, the stub replays that on stderr and
exits 1, which is how `gh` answers an unresolvable repo, an expired token, or a
search qualifier GitHub rejects. `fixtures/gh/pr-mix-list-failure` is that case,
and it exists because a failed listing and an empty window used to render
identically.

## Adding a fixture

A case usually needs new input. A Maven fixture is a directory under
`fixtures/maven/` with a root `pom.xml`, the
files it needs, a `README.md` with the expected counts and why the layout
matters, and an `expected.txt`. Keep counts distinct across modules: equal counts
make the descending sort fall back to `sort`'s last-resort comparison, which is
not behaviour worth pinning in a golden file. Note that git does not track empty
directories, so a directory that exists only to be empty cannot be expressed.

A gh scenario is a directory under `fixtures/gh/` holding any of the data files
listed in the header of `tests/stubs/gh`. Adding one should not require editing
the stub. If it does (a new subcommand, a new flag), extend the flag table there;
the stub exits 64 on anything it does not recognise rather than guessing, so a
tool that grows a new gh invocation fails loudly instead of being served the
wrong file.

## Keeping the golden files honest

The golden files were captured from the tools as they stood when the fixtures
landed. They are regenerated by the same commands their READMEs document, with
stdout redirected into the golden file. Regenerating one is legitimate when a
tool's output is deliberately changed. Regenerating one to make a test pass,
without being able to say which change in `tools/` moved the number and why, is
the failure this whole directory exists to catch.

When you do regenerate one, check the regeneration rather than eyeballing it.
`fixtures/gh/pr-mix-basic/expected-pr-mix.txt` was regenerated for TASK-6, which
replaced truncating integer division in the summary with awk, and the check was
that every PR's class line and every integer count came out byte-identical to the
previous golden, with only the percentage formatting moved. A regeneration that
cannot be reduced to a statement of that shape is a finding, not a chore.
