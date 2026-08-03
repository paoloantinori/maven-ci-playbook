#!/usr/bin/env bash
# tests/checks/check-shared-figures.sh -- the docs agree with shared-figures.conf.
#
#   ./tests/checks/check-shared-figures.sh [ROOT]
#
# The defect this guards: the same measured quantity is stated in several
# documents, and they drift. `app`'s share of Apicurio Registry's test files was
# published as 49.4% in case-studies/scalpel-affected-modules.md while the
# playbook it cited said 48.6%, and the reactor total was 615 in one place and
# 625 in the other. Nothing caught either, because nothing in the repository
# knew the two were the same number.
#
# The manifest declares each shared figure once, with its value, where it came
# from and when it was measured. This asserts that every stated occurrence
# agrees. That inverts the problem: instead of noticing drift, you update the
# manifest, and the documents that disagree name themselves.
#
# HOW A FIGURE IS FOUND. A figure declares one or more `pattern` lines, each a
# literal phrase with `{N}` standing where the number goes:
#
#   pattern = holds {N}% of test files
#
# The phrase is matched literally (PCRE \Q...\E, so punctuation and backticks
# need no escaping) and the number in the `{N}` position must equal the declared
# value. Whitespace inside a phrase matches any whitespace including a newline,
# because the documents wrap at about 80 columns and a phrase straddles a line
# break as often as not. An `exempt` is tested against the line the number
# itself sits on. Matching a phrase rather than a bare number is what lets this repository
# keep its superseded figures: a "Figures corrected" note says "gave that share
# as 49.4%", which is not the canonical phrase and is not matched, while a
# document that states 49.4% as the current share is. See the header of
# shared-figures.conf for the rule that follows from this, and `exempt` for the
# escape hatch when a correction note does restate the phrase.
#
# WHY EVERY PATTERN MUST MATCH AT LEAST ONCE. A phrase-based check has exactly
# one silent failure mode: the phrase stops appearing (someone rewords the
# sentence, or the pattern had a typo from the start), the check finds nothing to
# compare and passes on having done nothing. So a pattern that matches no line is
# an error, and so is an `exempt` that exempts no line. Everything this check
# can fail to notice is turned into something it fails loudly on.
#
# Exit status: 0 when every occurrence agrees with the manifest, 1 otherwise.
set -uo pipefail

ROOT="${1:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}"
MANIFEST="${SHARED_FIGURES_MANIFEST:-$ROOT/shared-figures.conf}"

if [[ ! -f "$MANIFEST" ]]; then
  printf 'check-shared-figures: no manifest at %s\n' "$MANIFEST" >&2
  exit 1
fi

trim() {
  local s="$1"
  s="${s#"${s%%[![:space:]]*}"}"
  s="${s%"${s##*[![:space:]]}"}"
  printf '%s' "$s"
}

errors=0
report() {
  printf '%s\n' "$1" >&2
  errors=$((errors + 1))
}

# ---------------------------------------------------------------- the manifest

declare -A F_VALUE=() F_SOURCE=() F_MEASURED=() F_UNIT=() F_NOTE=()
declare -A F_PATTERNS=() F_EXEMPTS=() F_SEEN=()
figures=()
scan_paths=()
section=""
lineno=0

append() { # append ARRAYNAME ID VALUE -- newline-joined multi-value store
  local -n _arr="$1"
  local id="$2" val="$3"
  if [[ -n "${_arr[$id]:-}" ]]; then
    _arr["$id"]="${_arr[$id]}"$'\n'"$val"
  else
    _arr["$id"]="$val"
  fi
}

while IFS= read -r raw || [[ -n "$raw" ]]; do
  lineno=$((lineno + 1))
  line="$(trim "$raw")"
  [[ -z "$line" || "$line" == '#'* ]] && continue

  if [[ "$line" == '['*']' ]]; then
    section="${line:1:${#line}-2}"
    if [[ ! "$section" =~ ^[a-z0-9][a-z0-9-]*$ ]]; then
      report "$MANIFEST:$lineno: bad section id '$section' (lowercase, digits and dashes)"
      continue
    fi
    if [[ -n "${F_SEEN[$section]:-}" ]]; then
      report "$MANIFEST:$lineno: duplicate section [$section]"
      continue
    fi
    F_SEEN["$section"]=1
    [[ "$section" == "scan" ]] || figures+=("$section")
    continue
  fi

  if [[ "$line" != *=* ]]; then
    report "$MANIFEST:$lineno: not a section header and not a key = value line: $line"
    continue
  fi
  key="$(trim "${line%%=*}")"
  val="$(trim "${line#*=}")"
  if [[ -z "$section" ]]; then
    report "$MANIFEST:$lineno: '$key' appears before any section header"
    continue
  fi
  if [[ -z "$val" ]]; then
    report "$MANIFEST:$lineno: '$key' has an empty value"
    continue
  fi

  if [[ "$section" == "scan" ]]; then
    case "$key" in
      path) scan_paths+=("$val") ;;
      *)    report "$MANIFEST:$lineno: unknown key '$key' in [scan] (only 'path')" ;;
    esac
    continue
  fi

  case "$key" in
    value)
      [[ "$val" =~ ^[0-9]+(\.[0-9]+)?$ ]] ||
        report "$MANIFEST:$lineno: value '$val' is not a plain number"
      [[ -z "${F_VALUE[$section]:-}" ]] ||
        report "$MANIFEST:$lineno: [$section] declares 'value' twice"
      F_VALUE["$section"]="$val" ;;
    source)
      F_SOURCE["$section"]="$val" ;;
    measured)
      [[ "$val" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] ||
        report "$MANIFEST:$lineno: measured '$val' is not a YYYY-MM-DD date"
      F_MEASURED["$section"]="$val" ;;
    unit)
      # shellcheck disable=SC2034 # stored for human reference (see conf header) but not read back by this check
      F_UNIT["$section"]="$val" ;;
    note)
      # shellcheck disable=SC2034 # stored for human reference (see conf header) but not read back by this check
      F_NOTE["$section"]="$val" ;;
    pattern)
      # shellcheck disable=SC1003 # the *'\'* glob below intentionally matches a literal backslash in the pattern value
      case "$val" in
        *'\'*) report "$MANIFEST:$lineno: pattern contains a backslash, which the literal matcher cannot carry: $val" ;;
      esac
      # grep -c counts matching lines, and a pattern is one line, so the
      # occurrences are counted with wc instead: two {N} must fail as loudly as
      # none, since the extractor can only carry one number per pattern.
      if [[ "$(grep -o '{N}' <<<"$val" | wc -l)" != "1" ]]; then
        report "$MANIFEST:$lineno: pattern must contain exactly one {N}: $val"
      fi
      append F_PATTERNS "$section" "$val" ;;
    exempt)
      append F_EXEMPTS "$section" "$val" ;;
    *)
      report "$MANIFEST:$lineno: unknown key '$key' in [$section]" ;;
  esac
done < "$MANIFEST"

for id in "${figures[@]}"; do
  [[ -n "${F_VALUE[$id]:-}"    ]] || report "$MANIFEST: [$id] has no 'value'"
  [[ -n "${F_SOURCE[$id]:-}"   ]] || report "$MANIFEST: [$id] has no 'source'"
  [[ -n "${F_MEASURED[$id]:-}" ]] || report "$MANIFEST: [$id] has no 'measured' date"
  [[ -n "${F_PATTERNS[$id]:-}" ]] || report "$MANIFEST: [$id] has no 'pattern'"
done
(( ${#figures[@]} > 0 )) || report "$MANIFEST: declares no figures"
(( ${#scan_paths[@]} > 0 )) || report "$MANIFEST: [scan] declares no paths"

if (( errors > 0 )); then
  printf '\ncheck-shared-figures: the manifest itself is malformed (%d problem(s)).\n' "$errors" >&2
  exit 1
fi

# ------------------------------------------------------------------ the corpus

files=()
for p in "${scan_paths[@]}"; do
  abs="$ROOT/$p"
  if [[ -f "$abs" ]]; then
    files+=("$abs")
  elif [[ -d "$abs" ]]; then
    mapfile -t found < <(find "$abs" -type f -name '*.md' | sort)
    (( ${#found[@]} > 0 )) || report "$MANIFEST: [scan] path '$p' contains no Markdown files"
    files+=("${found[@]}")
  else
    report "$MANIFEST: [scan] path '$p' does not exist under $ROOT"
  fi
done
(( ${#files[@]} > 0 )) || report "$MANIFEST: [scan] matched no files at all"

if (( errors > 0 )); then
  printf '\ncheck-shared-figures: the scan corpus could not be resolved.\n' >&2
  exit 1
fi

# ------------------------------------------------------------------ the checks

# literal_re LITERAL -- PCRE matching that literal text, with every run of
# whitespace in it allowed to be any whitespace including a newline. The
# documents are wrapped at about 80 columns, so a declared phrase routinely
# straddles a line break and a line-by-line grep would miss it; worse, it would
# miss it silently on the day someone reflowed a paragraph. \Q...\E carries the
# literal words, so backticks, asterisks, parentheses and percent signs in a
# phrase need no escaping in the manifest.
literal_re() {
  local s="$1" out="" word first=1
  local -a words
  read -r -a words <<<"$s"
  if (( ${#words[@]} == 0 )); then
    [[ -n "$s" ]] && out='\s+'
    printf '%s' "$out"
    return
  fi
  [[ "$s" == [[:space:]]* ]] && out='\s+'
  for word in "${words[@]}"; do
    if (( first )); then first=0; else out+='\s+'; fi
    out+="\\Q${word}\\E"
  done
  [[ "$s" == *[[:space:]] ]] && out+='\s+'
  printf '%s' "$out"
}

# line_of FILE BYTE_OFFSET -- the 1-based line the offset falls on.
line_of() {
  local file="$1" offset="$2" before
  before="$(head -c "$offset" "$file" | wc -l)"
  printf '%s' "$((before + 1))"
}

occurrences=0
for id in "${figures[@]}"; do
  value="${F_VALUE[$id]}"
  mapfile -t patterns <<<"${F_PATTERNS[$id]}"
  mapfile -t exempts <<<"${F_EXEMPTS[$id]:-}"
  unset used_exempt
  declare -A used_exempt=()

  for pattern in "${patterns[@]}"; do
    prefix="$(literal_re "${pattern%%\{N\}*}")"
    suffix="$(literal_re "${pattern#*\{N\}}")"
    # \K drops the prefix from what -o prints and the lookahead keeps the suffix
    # out of it, so -o prints exactly the number and -b gives the number's own
    # byte offset. -z reads the file as one record, which is what lets \s+ cross
    # a line break.
    re="${prefix}\\K[0-9]+(?:\\.[0-9]+)?(?=${suffix})"
    matched=0
    for file in "${files[@]}"; do
      while IFS= read -r -d '' hit; do
        offset="${hit%%:*}"
        num="${hit#*:}"
        hitline="$(line_of "$file" "$offset")"
        content="$(sed -n "${hitline}p" "$file")"
        exempt_hit=""
        for e in "${exempts[@]}"; do
          [[ -n "$e" ]] || continue
          if [[ "$content" == *"$e"* ]]; then
            exempt_hit="$e"
            break
          fi
        done
        if [[ -n "$exempt_hit" ]]; then
          used_exempt["$exempt_hit"]=1
          continue
        fi
        matched=$((matched + 1))
        occurrences=$((occurrences + 1))
        [[ "$num" == "$value" ]] && continue
        report "$(printf '%s:%s: [%s] is %s (measured %s) but this line states %s\n    pattern: %s\n    line:    %s' \
          "${file#"$ROOT"/}" "$hitline" "$id" "$value" "${F_MEASURED[$id]}" "$num" "$pattern" "$(trim "$content")")"
      done < <(grep -Pboz -o -- "$re" "$file")
    done
    if (( matched == 0 )); then
      report "$(printf '%s: [%s] pattern matched no unexempted text in the scanned documents\n    pattern: %s\n    Reword the pattern to the phrase the documents now use, or drop it.' \
        "$MANIFEST" "$id" "$pattern")"
    fi
  done

  for e in "${exempts[@]}"; do
    [[ -n "$e" ]] || continue
    [[ -n "${used_exempt[$e]:-}" ]] && continue
    report "$(printf '%s: [%s] exempt matched no line, so it exempts nothing\n    exempt: %s' \
      "$MANIFEST" "$id" "$e")"
  done
done

if (( errors > 0 )); then
  printf '\ncheck-shared-figures: %d problem(s) across %d figure(s) and %d document(s).\n' \
    "$errors" "${#figures[@]}" "${#files[@]}" >&2
  printf 'If a figure was re-measured, update shared-figures.conf and every document\n' >&2
  printf 'together, and keep the superseded value in a correction note. See\n' >&2
  printf 'CONTRIBUTING.md, "Shared figures".\n' >&2
  exit 1
fi

printf 'check-shared-figures: %d figure(s), %d occurrence(s), %d document(s), all agree.\n' \
  "${#figures[@]}" "$occurrences" "${#files[@]}"
