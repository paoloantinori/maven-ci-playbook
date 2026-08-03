#!/usr/bin/env bash
# tests/checks/check-em-dash.sh -- no em-dash in prose, with one escape hatch.
#
#   ./tests/checks/check-em-dash.sh [ROOT]
#
# The rule (CONTRIBUTING.md, "Prose conventions"): U+2014 must not appear in a
# Markdown file. The rule is unchanged. What is new is that a line carrying the
# literal marker
#
#   <!-- allow-em-dash -->
#
# is exempt, so a document can quote the character to explain the convention or
# to show a before-and-after example. Without that, no file could name the
# character it bans, and CONTRIBUTING.md had to refer to it by code point.
#
# WHY A PER-LINE MARKER rather than skipping fenced code blocks, which is where
# a quoted example would usually sit. Fence-aware skipping means tracking state
# across lines, and its failure mode is silent and wide: an unclosed fence
# exempts everything after it, and the check goes green on a file it stopped
# reading properly. A per-line marker has no state, exempts exactly one line,
# and shows up in the diff of the line it exempts, so each exemption is a
# deliberate reviewable act. That is the trade this repository makes everywhere
# else: a dumb check that fails loudly beats a clever one that misses quietly.
#
# A marker on a line with no em-dash is itself an error. Exemptions that no
# longer exempt anything otherwise accumulate silently and pre-authorise a
# future em-dash on that line.
#
# HTML comments are not rendered by Markdown, so the marker is invisible in the
# published document. Inside a fenced code block it would be shown verbatim; a
# multi-line quoted example therefore wants its lines marked individually, or
# the example written as prose with the character in backticks, which is what
# CONTRIBUTING.md does.
#
# Exit status: 0 when every em-dash is on a marked line and every marker is
# used, 1 otherwise.
set -uo pipefail

ROOT="${1:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}"
MARKER='<!-- allow-em-dash -->'
# Written as an escape rather than as the character itself, so that this file
# does not have to exempt its own source.
EM_DASH='\x{2014}'

if [[ ! -d "$ROOT" ]]; then
  printf 'check-em-dash: no directory at %s\n' "$ROOT" >&2
  exit 1
fi

mapfile -t files < <(find "$ROOT" -type f -name '*.md' -not -path '*/.git/*' | sort)
if (( ${#files[@]} == 0 )); then
  printf 'check-em-dash: no Markdown files under %s\n' "$ROOT" >&2
  exit 1
fi

violations=0
exempted=0
stale=0

for f in "${files[@]}"; do
  rel="${f#"$ROOT"/}"
  while IFS=: read -r lineno content; do
    if [[ "$content" == *"$MARKER"* ]]; then
      exempted=$((exempted + 1))
      continue
    fi
    violations=$((violations + 1))
    printf '%s:%s: em-dash (U+2014) in prose\n' "$rel" "$lineno" >&2
    printf '    %s\n' "$content" >&2
  done < <(grep -nP "$EM_DASH" "$f")

  while IFS=: read -r lineno content; do
    grep -qP "$EM_DASH" <<<"$content" && continue
    stale=$((stale + 1))
    printf '%s:%s: stale %s marker on a line with no em-dash\n' "$rel" "$lineno" "$MARKER" >&2
    printf '    %s\n' "$content" >&2
  done < <(grep -nF "$MARKER" "$f")
done

if (( violations > 0 || stale > 0 )); then
  printf '\ncheck-em-dash: %d em-dash(es) in prose, %d stale marker(s), across %d file(s).\n' \
    "$violations" "$stale" "${#files[@]}" >&2
  cat >&2 <<EOF
Use a period and a new sentence, parentheses, a comma, or \` -- \`. If the
character is being quoted on purpose, put $MARKER on that line.
EOF
  exit 1
fi

printf 'check-em-dash: 0 em-dashes in prose across %d file(s), %d marked exemption(s).\n' \
  "${#files[@]}" "$exempted"
