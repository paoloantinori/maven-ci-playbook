# shellcheck shell=bash
# tests/lib/gh-stub.sh -- source this to point a tool at the gh stub.
#
#   . tests/lib/gh-stub.sh
#   gh_stub_activate pr-mix-basic
#   ./tools/assess-pr-mix.sh --repo owner/name --config "$GH_STUB_DIR/pr-mix.conf"
#   gh_stub_deactivate
#
# gh_stub_activate puts tests/stubs first on PATH (which supplies both the gh
# stub and the fast sleep), points GH_STUB_DIR at the named scenario, and gives
# the run a private state directory so multi-attempt scenarios start from
# attempt 1 every time. gh_stub_deactivate removes that state and restores PATH.
#
# $GH_STUB_LOG holds one line per stubbed call, including the sleep durations a
# retry loop asked for.

GH_STUB_TESTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

gh_stub_activate() {
  local scenario="${1:-}"
  if [[ -z "$scenario" ]]; then
    printf 'gh_stub_activate: usage: gh_stub_activate <scenario>\n' >&2
    return 1
  fi
  GH_STUB_DIR="$GH_STUB_TESTS_DIR/fixtures/gh/$scenario"
  if [[ ! -d "$GH_STUB_DIR" ]]; then
    printf 'gh_stub_activate: no such scenario: %s\n' "$GH_STUB_DIR" >&2
    return 1
  fi
  GH_STUB_STATE="$(mktemp -d)"
  GH_STUB_LOG="$GH_STUB_STATE/calls.log"
  : >"$GH_STUB_LOG"
  case "$PATH" in
    "$GH_STUB_TESTS_DIR/stubs:"*) ;;
    *) PATH="$GH_STUB_TESTS_DIR/stubs:$PATH" ;;
  esac
  export GH_STUB_DIR GH_STUB_STATE GH_STUB_LOG PATH
  # Fail loudly if the stub is not what `gh` resolves to. Without this check a
  # lost exec bit is nearly invisible: the real gh answers `pr list --search`
  # for a nonexistent repo with an empty list and exit 0, so assess-pr-mix.sh
  # prints "No PRs found in range" and a test would score a broken harness as a
  # legitimate empty-result case.
  local resolved
  resolved="$(command -v gh || true)"
  if [[ "$resolved" != "$GH_STUB_TESTS_DIR/stubs/gh" ]]; then
    printf 'gh_stub_activate: gh resolves to "%s", expected the stub at "%s". Is it executable?\n' \
      "${resolved:-<none>}" "$GH_STUB_TESTS_DIR/stubs/gh" >&2
    return 1
  fi
}

gh_stub_deactivate() {
  if [[ -n "${GH_STUB_STATE:-}" && -d "${GH_STUB_STATE:-}" ]]; then
    rm -rf "$GH_STUB_STATE"
  fi
  PATH="${PATH#"$GH_STUB_TESTS_DIR/stubs:"}"
  export PATH
  unset GH_STUB_DIR GH_STUB_STATE GH_STUB_LOG
}
