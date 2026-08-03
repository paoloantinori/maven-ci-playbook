# shellcheck shell=bash
# tests/lib/assert.sh -- the whole test framework, in one sourceable file.
#
# A case file under tests/cases/ starts with:
#
#   #!/usr/bin/env bash
#   . "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"
#
# and then runs the tool and asserts on what came back:
#
#   run "$TOOLS_DIR/assess-test-weight.sh" "$MAVEN_FIXTURES/flat"
#   assert_status 0 "flat exits 0"
#   assert_contains "$RUN_OUT" "HUB: core" "core is flagged as the hub"
#
# There is no registration, no discovery inside a case file and no teardown to
# write: sourcing this installs an EXIT trap that prints the case's TAP plan and
# turns any failed assertion into a non-zero exit. tests/run-tests.sh reads only
# that exit status, so a case file is also runnable on its own.
#
# Deliberately dependency-free (bash and coreutils, nothing to install), which
# is the same bar the tools themselves are held to.
#
# Variables a case file may read:
#   REPO_ROOT        the repository checkout
#   TOOLS_DIR        where the scripts under test live; override it in the
#                    environment to run the same cases against another checkout
#                    of tools/, which is how a case is proved to fail against a
#                    pre-fix implementation (see tests/README.md)
#   TESTS_DIR        this directory's parent
#   MAVEN_FIXTURES   tests/fixtures/maven
#   GH_FIXTURES      tests/fixtures/gh
#   TEST_TMP         a scratch directory, removed when the case exits
#   RUN_OUT RUN_ERR RUN_STATUS RUN_OUT_FILE RUN_ERR_FILE   set by run()

set -uo pipefail

TESTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPO_ROOT="$(cd "$TESTS_DIR/.." && pwd)"
TOOLS_DIR="${TOOLS_DIR:-$REPO_ROOT/tools}"
# The fixture roots and the run() results below are read by the case files that
# source this, which shellcheck cannot see from here. Disabled one assignment at
# a time rather than file-wide, so a genuinely unused variable in the framework
# itself still gets reported.
# shellcheck disable=SC2034
MAVEN_FIXTURES="$TESTS_DIR/fixtures/maven"
# shellcheck disable=SC2034
GH_FIXTURES="$TESTS_DIR/fixtures/gh"
TEST_TMP="$(mktemp -d)"

_assert_total=0
_assert_failed=0

# Assigned here so `set -u` cannot trip a case that reads one before calling
# run(); they are read by the case files, which shellcheck cannot see from here.
# shellcheck disable=SC2034
{
  RUN_OUT=""
  RUN_ERR=""
  RUN_STATUS=0
  RUN_OUT_FILE=""
  RUN_ERR_FILE=""
}

_pass() {
  _assert_total=$((_assert_total + 1))
  printf 'ok %d - %s\n' "$_assert_total" "$1"
}

_fail() {
  _assert_total=$((_assert_total + 1))
  _assert_failed=$((_assert_failed + 1))
  printf 'not ok %d - %s\n' "$_assert_total" "$1"
}

# Diagnostics are indented and '#'-prefixed so they cannot be mistaken for
# another assertion line when a case is read in a CI log.
_diag() {
  [[ -n "${1:-}" ]] || return 0
  printf '%s\n' "$1" | sed 's/^/#     /'
}

# run CMD [ARG...] -- execute, capture, never abort the case.
# Sets RUN_STATUS, RUN_OUT, RUN_ERR and the two files they were read from
# (files, so a golden comparison stays byte-exact including trailing newlines).
run() {
  RUN_OUT_FILE="$TEST_TMP/run.out"
  RUN_ERR_FILE="$TEST_TMP/run.err"
  RUN_STATUS=0
  "$@" >"$RUN_OUT_FILE" 2>"$RUN_ERR_FILE" || RUN_STATUS=$?
  # shellcheck disable=SC2034  # read by the case file, not here
  RUN_OUT="$(cat "$RUN_OUT_FILE")"
  RUN_ERR="$(cat "$RUN_ERR_FILE")"
}

assert_status() {
  local expected="$1" desc="$2"
  if [[ "$RUN_STATUS" == "$expected" ]]; then
    _pass "$desc"
  else
    _fail "$desc"
    _diag "expected exit $expected, got $RUN_STATUS"
    _diag "stderr: ${RUN_ERR:-<empty>}"
  fi
}

# Non-zero rather than a specific code: several of these paths only promise to
# fail loudly, and pinning 1 would make the test fail for the right behaviour.
assert_status_nonzero() {
  local desc="$1"
  if [[ "$RUN_STATUS" != "0" ]]; then
    _pass "$desc"
  else
    _fail "$desc"
    _diag "expected a non-zero exit, got 0"
  fi
}

assert_eq() {
  local expected="$1" actual="$2" desc="$3"
  if [[ "$actual" == "$expected" ]]; then
    _pass "$desc"
  else
    _fail "$desc"
    _diag "expected: $expected"
    _diag "actual:   $actual"
  fi
}

assert_contains() {
  local haystack="$1" needle="$2" desc="$3"
  if [[ "$haystack" == *"$needle"* ]]; then
    _pass "$desc"
  else
    _fail "$desc"
    _diag "missing substring: $needle"
    _diag "in: ${haystack:-<empty>}"
  fi
}

assert_not_contains() {
  local haystack="$1" needle="$2" desc="$3"
  if [[ "$haystack" != *"$needle"* ]]; then
    _pass "$desc"
  else
    _fail "$desc"
    _diag "unexpected substring: $needle"
    _diag "in: $haystack"
  fi
}

assert_matches() {
  local haystack="$1" regex="$2" desc="$3"
  if [[ "$haystack" =~ $regex ]]; then
    _pass "$desc"
  else
    _fail "$desc"
    _diag "no match for regex: $regex"
    _diag "in: ${haystack:-<empty>}"
  fi
}

# For the side effects a test is asserting did NOT happen, where the evidence is
# a file that must never have been created.
assert_not_exists() {
  local path="$1" desc="$2"
  if [[ ! -e "$path" ]]; then
    _pass "$desc"
  else
    _fail "$desc"
    _diag "this path exists and must not: $path"
  fi
}

assert_empty() {
  local value="$1" desc="$2"
  if [[ -z "$value" ]]; then
    _pass "$desc"
  else
    _fail "$desc"
    _diag "expected nothing, got: $value"
  fi
}

# assert_golden GOLDEN_FILE ACTUAL_FILE DESC -- byte-exact, with the diff shown
# on failure. The diff is the whole point: "the output changed" is not a finding,
# "this line changed" is.
assert_golden() {
  local golden="$1" actual="$2" desc="$3" diff_out
  if [[ ! -f "$golden" ]]; then
    _fail "$desc"
    _diag "no golden file at $golden"
    return
  fi
  if diff_out="$(diff -u "$golden" "$actual" 2>&1)"; then
    _pass "$desc"
  else
    _fail "$desc"
    _diag "$diff_out"
  fi
}

# The Maven tool echoes its resolved repo root, which is machine specific. The
# goldens carry @FIXTURE@ in its place; this rewrites a captured file the same
# way. Bash substitution rather than sed, so a path containing sed
# metacharacters cannot corrupt the comparison.
normalize_fixture_path() {
  local file="$1" abs="$2" content
  content="$(cat "$file")"
  printf '%s\n' "${content//"$abs"/@FIXTURE@}" >"$file"
}

# skip_all REASON -- the whole case cannot run here. Exit 77 (the autotools
# convention) is what tests/run-tests.sh reads as "skipped" rather than "passed".
skip_all() {
  printf '# SKIP %s\n' "$1"
  exit 77
}

_assert_finish() {
  local status=$?
  # A case may chmod a fixture copy unreadable to exercise the unreadable-module
  # path; rm -rf cannot descend into that, so permissions are restored first.
  if [[ -n "${TEST_TMP:-}" && -d "${TEST_TMP:-}" ]]; then
    chmod -R u+rwX "$TEST_TMP" 2>/dev/null || true
    rm -rf "$TEST_TMP"
  fi
  printf '1..%d\n' "$_assert_total"
  if (( _assert_failed > 0 )); then
    printf '# %d of %d assertion(s) FAILED\n' "$_assert_failed" "$_assert_total"
    exit 1
  fi
  # An exit status the assertions did not produce (a syntax error, an
  # unbound variable in the case file itself) must not be masked by this trap.
  exit "$status"
}
trap _assert_finish EXIT

if [[ ! -d "$TOOLS_DIR" ]]; then
  printf 'assert.sh: TOOLS_DIR does not exist: %s\n' "$TOOLS_DIR" >&2
  exit 1
fi
