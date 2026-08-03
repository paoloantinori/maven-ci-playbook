#!/usr/bin/env bash
# tests/checks/check-awk-locale-pinning.sh -- every awk in tools/ is LC_ALL=C.
#
#   ./tests/checks/check-awk-locale-pinning.sh [ROOT]
#
# The defect this guards (found by the TASK-28 review, fixed in the same pass):
# assess-test-weight.sh formats the hub percentage with one awk and re-parses it
# with another for the comparison, so both ends have to agree on the decimal
# separator. Under a comma-decimal locale a POSIX-mode awk formats 33.3 as
# "33,3", which the comparison coerces to 33, and a module over the threshold is
# silently not flagged as a hub, at exit 0. The fix pins LC_ALL=C on every awk
# call so the arithmetic no longer depends on the environment.
#
# tests/cases/test-weight-numeric-locale.sh guards the effect, but only where a
# comma-decimal locale and an awk that honours it are both present; a stock
# GitHub runner ships mawk, which ignores LC_NUMERIC, so that case used to skip
# there. This checks the fix's SHAPE instead, which needs neither, and it runs
# everywhere. The two are complementary and neither replaces the other: this one
# cannot tell a correctly pinned awk from a wrongly written one, and the case
# cannot run where the locale mechanism is unavailable.
#
# The realistic regression is someone adding a new awk call without the prefix,
# and that is exactly what a shape check catches.
#
# Scope is tools/ only. tests/ deliberately runs awk unpinned: the locale case
# probes the runner's awk under LC_ALL=<locale> on purpose, and pinning that
# probe would defeat it.
#
# Exit status: 0 when every awk invocation is pinned, 1 otherwise.
set -uo pipefail

ROOT="${1:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}"
TOOLS_DIR="$ROOT/tools"

if [[ ! -d "$TOOLS_DIR" ]]; then
  printf 'check-awk-locale-pinning: no tools directory at %s\n' "$TOOLS_DIR" >&2
  exit 1
fi

mapfile -t files < <(find "$TOOLS_DIR" -type f -name '*.sh' | sort)
if (( ${#files[@]} == 0 )); then
  printf 'check-awk-locale-pinning: no shell scripts under %s\n' "$TOOLS_DIR" >&2
  exit 1
fi

# A comment-only line is skipped: these tools explain in prose why the pin is
# there, and that prose names awk. A line with code on it is checked whole,
# trailing comment included, so a mention of awk in a trailing comment is a
# false positive. That direction is deliberate: it fails loudly and is fixed by
# rewording, where the alternative (stripping trailing comments) would need to
# find the comment character in a line that may quote it, and would fail by
# missing a real unpinned awk instead.
#
# The negative lookbehind is the whole rule: an awk token that is not preceded
# by exactly "LC_ALL=C " is a violation. gawk, mawk and nawk are covered too,
# since naming the implementation directly bypasses the pin just as well.
violations=0
pinned=0
for f in "${files[@]}"; do
  rel="${f#"$ROOT"/}"
  # IFS=: with content as the last field: the line number is split off at the
  # first colon and everything after it, colons and indentation included, stays
  # in $content.
  while IFS=: read -r lineno content; do
    [[ "$content" =~ ^[[:space:]]*# ]] && continue
    while IFS= read -r hit; do
      violations=$((violations + 1))
      printf '%s:%s: unpinned awk invocation (%s)\n' "$rel" "$lineno" "$hit" >&2
      printf '    %s\n' "$content" >&2
    done < <(grep -oP '(?<!LC_ALL=C )\b[gmn]?awk\b' <<<"$content")
    while IFS= read -r _; do
      pinned=$((pinned + 1))
    done < <(grep -oP '(?<=LC_ALL=C )\b[gmn]?awk\b' <<<"$content")
  done < <(grep -nP '\b[gmn]?awk\b' "$f")
done

if (( violations > 0 )); then
  printf '\ncheck-awk-locale-pinning: %d unpinned awk invocation(s) in %d file(s).\n' \
    "$violations" "${#files[@]}" >&2
  cat >&2 <<'EOF'
Every awk in tools/ must be written as `LC_ALL=C awk`, so that a
comma-decimal locale cannot change what the tool computes. See
tests/cases/test-weight-numeric-locale.sh for the defect this prevents.
EOF
  exit 1
fi

printf 'check-awk-locale-pinning: %d pinned awk invocation(s) in %d file(s), 0 unpinned.\n' \
  "$pinned" "${#files[@]}"
