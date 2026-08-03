#!/usr/bin/env bash
# @help
# assess-pr-mix.sh -- Classify merged PRs by which CI path filters they trigger.
#
# Measurement #3 from playbook/01-assess-first.md: before adopting
# affected-module detection, find out what your PRs actually touch. A
# technique that only pays off for PRs outside a "hub" module's dependency
# closure is worthless if that's 0% of your real PR traffic -- you only find
# that out by sampling actual merged PRs against your actual CI path filters,
# not by reading the technique's marketing.
#
# Generalized from Apicurio Registry's scripts/classify-prs.sh. The original
# hardcoded registry module paths; this version reads them from a config file
# so the tool works against any Maven repo's real path-filter definitions
# (copy them out of your dorny/paths-filter block, don't invent new ones).
#
# Usage:
#   ./assess-pr-mix.sh --repo OWNER/NAME --config FILE [--since YYYY-MM-DD] [--until YYYY-MM-DD] [--limit N] [--json]
#
# --json          emit the table's data as JSON on stdout instead of the human
#                 table and summary, for callers that parse the output. Same
#                 fields, same numbers, same source of truth: {repo, range,
#                 limit, prs:[{pr,title,classification}], summary:{listed,
#                 classified, dropped:{total,rate,api,empty},
#                 counts:{hub_affected,beneficiary,ci_only,no_unit},
#                 triggers_unit, beneficiary_share}}. The prs array carries one
#                 entry per listed PR (drops included), mirroring the human table
#                 which prints DROPPED(api)/EMPTY_DIFF rows.
#
# Config file (parsed as data, NOT executed; see tools/pr-mix-config.example.conf):
#   JAVA_PATTERNS   grep -E regex: paths that trigger your unit-test job(s).
#   CI_PATTERNS     grep -E regex: paths that are CI/workflow config only.
#   HUB_CLOSURE_PATTERNS
#                   grep -E regex: paths in the hub module's (the module
#                   flagged by assess-test-weight.sh) dependency closure --
#                   i.e. the modules whose change forces the hub's tests to
#                   run under whatever affected-module tool you're evaluating.
#
#   Format: one KEY=VALUE per line, which is what the shipped example already
#   looks like. Blank lines, lines whose first non-blank character is '#', and a
#   trailing '# comment' after a value are ignored. The value may be
#   single-quoted, double-quoted or bare, and in all three cases it is taken
#   LITERALLY: no variable expansion, no command substitution, no backslash
#   escapes, so a '$' or a backtick in a pattern is just that character. Only
#   the three keys above are accepted; anything else is an error rather than a
#   silent no-op.
#
# Classification per PR (mirrors classify-prs.sh's four buckets, generalized):
#   HUB_AFFECTED = touches the hub's dependency closure (hub tests always run)
#   BENEFICIARY  = triggers unit tests but does NOT touch the hub closure
#                  (an affected-module tool could skip the hub's tests here)
#   CI_ONLY      = triggers unit tests only via CI_PATTERNS (workflow files);
#                  most affected-module tools force a full build for these
#   NO_UNIT      = doesn't trigger unit tests at all (docs, UI-only, etc.)
#
# Two further outcomes are reported but not classified, because they are
# absences of data rather than PR classes:
#   DROPPED(api) = `gh pr diff` failed for this PR (rate-limit responses are
#                  retried first; every other error is treated as permanent)
#   EMPTY_DIFF   = the PR reported no changed files
# Both are counted and reported. Silently skipping them would shrink the
# sample without shrinking the confidence of the BENEFICIARY figure below,
# which is exactly the failure this playbook exists to prevent.
#
# The BENEFICIARY count, as a share of total, is the real ceiling for any
# module-level test-skipping technique: it's the only bucket where skipping
# could plausibly happen.
# @end
set -euo pipefail

# Above this drop rate the BENEFICIARY figure is printed with an explicit
# warning rather than bare, since it is then a percentage of an unknown
# fraction of the intended window.
#
# 10 is a heuristic starting point, not a derived or measured value; nothing in
# this repository grounds it (same status as the 40% hub threshold, and the same
# honesty requirement). It is deliberately low-stakes: it gates only whether the
# caveat is printed, never the figure itself, and the listed/classified/dropped
# counts are always shown regardless. Getting it wrong costs a missing or a
# redundant warning, not a wrong number.
DROP_RATE_WARN_PCT=10

REPO=""
CONFIG=""
SINCE="$(date -d '14 days ago' +%Y-%m-%d 2>/dev/null || date -v-14d +%Y-%m-%d)"
UNTIL=""
LIMIT=100
JSON=0

# Under `set -u` a bare "$2" on a flag given without a value dies with a raw
# "unbound variable" trace and no usage line. Check first so the user gets an
# actionable error instead of a shell diagnostic.
require_value() {
  if [[ -z "${2:-}" ]]; then
    echo "Error: $1 requires a value." >&2
    exit 1
  fi
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --repo) require_value "$@"; REPO="$2"; shift 2 ;;
    --config) require_value "$@"; CONFIG="$2"; shift 2 ;;
    --since) require_value "$@"; SINCE="$2"; shift 2 ;;
    --until) require_value "$@"; UNTIL="$2"; shift 2 ;;
    --limit) require_value "$@"; LIMIT="$2"; shift 2 ;;
    --json) JSON=1; shift ;;
    -h|--help)
      # Print only the @help..@end block, not every column-0 comment: the file
      # carries maintainer rationale (find/pipefail interactions, rate-limit
      # tradeoffs) that is valuable in place but is not user help. The sentinels
      # delimit what a reader typing -h needs; everything else stays where it is.
      sed -n '/^# @help$/,/^# @end$/{/^# @/d;s/^# \?//;p}' "$0"
      exit 0
      ;;
    *) echo "Unknown argument: $1" >&2; exit 1 ;;
  esac
done

# A non-numeric --limit would reach `gh pr list --limit` and fail there with a
# less obvious message; catch it here alongside the other argument checks.
if ! [[ "$LIMIT" =~ ^[0-9]+$ ]] || [[ "$LIMIT" -lt 1 ]]; then
  echo "Error: --limit must be a positive integer, got: $LIMIT" >&2
  exit 1
fi

# --since/--until go straight into a GitHub search qualifier, which fails in a
# way that is hard to read back to the flag that caused it. The typo that
# motivates this check is a forgotten date (`--since --until 2026-01-01`):
# require_value only rejects a missing value, not a value that is plainly the
# next flag, so SINCE would silently become "--until" and the search would be
# run over a window nobody asked for.
for datevar in SINCE UNTIL; do
  if [[ -n "${!datevar}" && ! "${!datevar}" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]]; then
    echo "Error: --${datevar,,} must be YYYY-MM-DD, got: ${!datevar}" >&2
    exit 1
  fi
done

if [[ -z "$REPO" || -z "$CONFIG" ]]; then
  echo "Usage: $0 --repo OWNER/NAME --config FILE [--since YYYY-MM-DD] [--until YYYY-MM-DD] [--limit N]" >&2
  exit 1
fi

if [[ ! -f "$CONFIG" ]]; then
  echo "Error: config file not found: $CONFIG" >&2
  exit 1
fi

# The config file is parsed, never executed. It used to be `source "$CONFIG"`,
# which runs the whole file as bash with the invoking user's privileges. Its
# actual content is three assignments of grep -E alternations, so it never
# needed a shell interpreter, and "sourced" becomes arbitrary code execution the
# moment a config comes from anywhere but the reader's own hands -- which this
# repository actively invites by shipping tools/pr-mix-config.example.conf as a
# starting point, and which gets worse if the tool is ever pointed at a config
# carried in a pull request.
#
# Parsing also fixes a diagnostic. Under `source`, a mistyped key was simply a
# variable nobody read, and the only symptom was the generic "config file must
# set X" below, which says nothing about the file having contained something.
# Here an unrecognised key is a hard error naming the line.
CONFIG_KEYS=(JAVA_PATTERNS CI_PATTERNS HUB_CLOSURE_PATTERNS)
declare -A CONFIG_VALUES=()

config_error() {
  local lineno="$1" reason="$2" line="$3"
  echo "Error: $CONFIG line $lineno: $reason" >&2
  echo "  $line" >&2
  echo "Expected KEY=VALUE, with KEY one of: ${CONFIG_KEYS[*]}" >&2
  echo "See tools/pr-mix-config.example.conf for the format." >&2
  exit 1
}

parse_config() {
  local lineno=0 line key rest known candidate
  # Regexes live in variables because an unquoted variable on the right of =~ is
  # the one form bash documents as "treated as a regex"; a literal pattern would
  # need the quote characters backslash-escaped, and a backslash inside a
  # bracket expression is exactly where that convention stops being portable.
  #
  # A trailing comment must be preceded by whitespace, because that is where
  # bash puts the boundary too: in `KEY='a'#b` the '#' is an ordinary character
  # and the value is `a#b`, while in `KEY='a' #b` it starts a comment. Treating
  # the first form as a comment would hand back `a` where sourcing the file gave
  # `a#b`, and a value that quietly differs from the old loader is the one
  # outcome this rewrite is not allowed to produce. The unquoted branch keeps
  # an embedded '#' for the same reason; only the quoted branches then reject
  # `'a'#b` outright, as text after a closing quote that means nothing here.
  local re_assign='^[[:space:]]*([A-Za-z_][A-Za-z0-9_]*)=(.*)$'
  local re_single="^'([^']*)'([[:space:]]+#.*)?[[:space:]]*\$"
  local re_double='^"([^"]*)"([[:space:]]+#.*)?[[:space:]]*$'
  local re_bare="^([^[:space:]\"']*)([[:space:]]+#.*)?[[:space:]]*\$"

  # `|| [[ -n "$line" ]]` so a final line with no trailing newline is still read.
  while IFS= read -r line || [[ -n "$line" ]]; do
    lineno=$((lineno + 1))
    # A CRLF file would otherwise carry the CR into the pattern, where it
    # matches nothing and is invisible in every message that quotes it back.
    line="${line%$'\r'}"

    if [[ "$line" =~ ^[[:space:]]*$ ]]; then
      continue
    fi
    if [[ "$line" =~ ^[[:space:]]*# ]]; then
      continue
    fi

    if ! [[ "$line" =~ $re_assign ]]; then
      config_error "$lineno" "not a KEY=VALUE assignment" "$line"
    fi
    key="${BASH_REMATCH[1]}"
    rest="${BASH_REMATCH[2]}"

    known=""
    for candidate in "${CONFIG_KEYS[@]}"; do
      if [[ "$candidate" == "$key" ]]; then
        known=1
        break
      fi
    done
    if [[ -z "$known" ]]; then
      config_error "$lineno" "unrecognised key '$key'" "$line"
    fi

    # Quoting is honoured but never interpreted: whichever form is used, the
    # captured text is the value verbatim. That is what a grep -E alternation
    # wants, and it is why a config can no longer smuggle in an expansion.
    case "$rest" in
      "'"*)
        if ! [[ "$rest" =~ $re_single ]]; then
          config_error "$lineno" "unterminated or malformed single-quoted value" "$line"
        fi
        ;;
      '"'*)
        if ! [[ "$rest" =~ $re_double ]]; then
          config_error "$lineno" "unterminated or malformed double-quoted value" "$line"
        fi
        ;;
      *)
        if ! [[ "$rest" =~ $re_bare ]]; then
          config_error "$lineno" "unquoted value contains a quote or unexpected trailing text" "$line"
        fi
        ;;
    esac
    # A repeated key takes the last assignment, which is what sourcing the file
    # did and is the only behaviour an existing config could depend on.
    CONFIG_VALUES["$key"]="${BASH_REMATCH[1]}"
  done < "$CONFIG"
}

parse_config

# Assigned unconditionally, so an exported JAVA_PATTERNS in the caller's
# environment cannot stand in for one the config file never set. Under `source`
# it could, and the "must set" check below would have passed on it.
JAVA_PATTERNS="${CONFIG_VALUES[JAVA_PATTERNS]-}"
CI_PATTERNS="${CONFIG_VALUES[CI_PATTERNS]-}"
HUB_CLOSURE_PATTERNS="${CONFIG_VALUES[HUB_CLOSURE_PATTERNS]-}"

for var in "${CONFIG_KEYS[@]}"; do
  if [[ -z "${!var}" ]]; then
    echo "Error: config file must set $var (see tools/pr-mix-config.example.conf)" >&2
    exit 1
  fi
done

UNIT_TRIGGER="$JAVA_PATTERNS|$CI_PATTERNS"

# Reject a malformed pattern here, where grep's exit status is still visible.
# The classification loop reads each pattern as `grep -qE ... && echo true ||
# echo false`, and that idiom folds grep's exit 2 (invalid regex) into "false",
# identically to a genuine non-match. One unbalanced paren in the config
# therefore sends EVERY PR to NO_UNIT and prints "Beneficiary share of
# classified: 0%" at exit 0, with nothing dropped, so not even the drop-rate
# warning fires. 0% is the disqualifying verdict in playbook/01-assess-first.md's
# decision table, which makes this the most expensive way this tool can be wrong.
# grep's own complaint does go to stderr, but it is easy to lose when the run is
# redirected into a report, which is how the assessment skill drives this tool.
#
# Matched against /dev/null: an empty file cannot match, so the status is 1 for
# any valid pattern and 2 for a broken one, with no pipeline to confuse it.
for var in "${CONFIG_KEYS[@]}" UNIT_TRIGGER; do
  grep_rc=0
  grep_msg=$(grep -E "${!var}" /dev/null 2>&1 >/dev/null) || grep_rc=$?
  if (( grep_rc > 1 )); then
    echo "Error: $var is not a valid 'grep -E' pattern, so every PR would be" >&2
    echo "misclassified rather than matched. grep reported: ${grep_msg}" >&2
    echo "  $var=${!var}" >&2
    exit 1
  fi
done

count_hub_affected=0
count_beneficiary=0
count_ci_only=0
count_no_unit=0
total=0
count_listed=0
count_dropped_api=0
count_dropped_empty=0

errfile=$(mktemp)
prfile=$(mktemp)
rowsfile=$(mktemp)
trap 'rm -f "$errfile" "$prfile" "$rowsfile"' EXIT

# Fetch one PR's changed-file list, retrying on rate-limit responses.
# Prints the list on stdout; returns non-zero if every attempt failed, so the
# caller can count the PR as dropped rather than treating an API failure as an
# empty diff (a distinction the previous `|| echo ""` erased).
fetch_pr_files() {
  local pr="$1" attempt=1 max=3 out
  while (( attempt <= max )); do
    if out=$(gh pr diff "$pr" --repo "$REPO" --name-only 2>"$errfile"); then
      printf '%s' "$out"
      return 0
    fi
    # Only a rate-limit response is worth waiting out. Anything else (deleted
    # PR, permissions, malformed diff) will fail identically on retry.
    #
    # Matching gh's human-facing stderr text is not a nice signal, but it is the
    # only one available: gh documents exactly four exit codes (0 success, 1 any
    # error, 2 cancelled, 4 auth required), so a rate limit is indistinguishable
    # from a 404 by status alone. The patterns cover both of GitHub's families,
    # primary ("API rate limit exceeded") and secondary ("You have exceeded a
    # secondary rate limit"), plus "abuse detection" for the older wording of the
    # latter. If GitHub ever rewords past all of them the retry simply does not
    # fire, and the PR is counted and printed as DROPPED(api) like any other
    # failure. That is the point of counting drops: this degrades into a visible,
    # reported gap in the sample, never into a quietly wrong percentage.
    if ! grep -qiE 'rate limit|429|abuse detection|secondary rate' "$errfile"; then
      return 1
    fi
    # Sleep between attempts only. A sleep after the final attempt buys nothing,
    # and against a sustained rate limit over a 100-PR window it added 15s per
    # PR (25 minutes) of pure wall-clock waste before the run gave up anyway.
    #
    # 5s then 10s is deliberately shorter than GitHub's own guidance, which is to
    # honour retry-after, or x-ratelimit-reset, or failing both to wait at least
    # a minute. This schedule therefore recovers a brief blip and gives up on a
    # real sustained limit rather than turning a 100-PR run into a multi-hour
    # one. Giving up is safe here only because the caller counts and prints the
    # drop: a sustained limit shows up as a high drop rate and the warning
    # against the beneficiary figure, which is the signal to re-run later.
    if (( attempt < max )); then
      sleep $(( attempt * 5 ))
    fi
    attempt=$(( attempt + 1 ))
  done
  return 1
}

RANGE="merged:>=$SINCE"
if [[ -n "$UNTIL" ]]; then
  RANGE="merged:${SINCE}..${UNTIL}"
fi

# The "Classifying..." banner and the table header are human output: under
# --json the whole stdout is the JSON object, so a stray line here would make
# the output unparseable. Printed to stderr they would survive (jq only reads
# stdout), but they carry no information a machine caller wants, so they are
# suppressed outright rather than redirected.
if [[ "$JSON" != "1" ]]; then
  echo "Classifying merged PRs in $REPO (limit=$LIMIT, range=$RANGE)..."
fi

# The PR list is fetched to a file first so its exit status can be checked. Fed
# straight into the loop as `done < <(gh pr list ...)` the status is invisible,
# and every way that call can fail (repo typo, expired token, network, a
# malformed --since that GitHub rejects as a search qualifier) arrives at the
# summary as zero listed PRs and prints "No PRs found in range." at exit 0. That
# is indistinguishable from the genuine empty-window answer, and it is the same
# silent sample shrink this tool exists to report on, one level further out.
# Reading from a file also keeps the loop body in this shell, which the counters
# below depend on: a `... | while read` pipe would run it in a subshell and lose
# every count_* increment the moment the loop exits.
if ! gh pr list --repo "$REPO" --state merged --limit "$LIMIT" --search "$RANGE" \
     --json number,title --jq '.[] | "\(.number)\t\(.title)"' > "$prfile" 2>"$errfile"; then
  echo "Error: gh pr list failed, so no sample was collected. This is a" >&2
  echo "data-collection failure, not a finding about $REPO. gh reported:" >&2
  sed 's/^/  /' "$errfile" >&2
  exit 1
fi

if [[ "$JSON" != "1" ]]; then
  echo ""
  printf "%-7s %-15s %s\n" "PR" "CLASS" "TITLE"
  printf "%s\n" "--------------------------------------------------------------"
fi

while IFS=$'\t' read -r pr title; do
  count_listed=$((count_listed + 1))

  if ! files=$(fetch_pr_files "$pr"); then
    count_dropped_api=$((count_dropped_api + 1))
    class="DROPPED(api)"
    printf '%s\t%s\t%s\n' "#$pr" "$class" "$title" >> "$rowsfile"
    if [[ "$JSON" != "1" ]]; then
      printf "%-7s %-15s %s\n" "#$pr" "$class" "${title:0:60}"
    fi
    continue
  fi
  if [[ -z "$files" ]]; then
    count_dropped_empty=$((count_dropped_empty + 1))
    class="EMPTY_DIFF"
    printf '%s\t%s\t%s\n' "#$pr" "$class" "$title" >> "$rowsfile"
    if [[ "$JSON" != "1" ]]; then
      printf "%-7s %-15s %s\n" "#$pr" "$class" "${title:0:60}"
    fi
    continue
  fi

  triggers_unit=$(echo "$files" | grep -qE "$UNIT_TRIGGER" && echo true || echo false)
  touches_java=$(echo "$files" | grep -qE "$JAVA_PATTERNS" && echo true || echo false)
  touches_hub_closure=$(echo "$files" | grep -qE "$HUB_CLOSURE_PATTERNS" && echo true || echo false)

  if [[ "$triggers_unit" == "false" ]]; then
    class="NO_UNIT"
    count_no_unit=$((count_no_unit + 1))
  elif [[ "$touches_hub_closure" == "true" ]]; then
    class="HUB_AFFECTED"
    count_hub_affected=$((count_hub_affected + 1))
  elif [[ "$touches_java" == "true" ]]; then
    class="BENEFICIARY"
    count_beneficiary=$((count_beneficiary + 1))
  else
    # Unit trigger fired only via CI_PATTERNS (e.g. .github/workflows/**):
    # most affected-module tools disable themselves on build-config changes
    # and fall back to a full build, so there's no skip benefit here either.
    class="CI_ONLY"
    count_ci_only=$((count_ci_only + 1))
  fi

  total=$((total + 1))
  # The full title goes to the TSV (the human table truncates to 60 cols with
  # ${title:0:60}; the JSON carries it untruncated, which is what a machine
  # caller wants). The pr id is stored as "#<n>" to mirror the table's column
  # exactly, so the JSON and the human label for a row cannot disagree.
  printf '%s\t%s\t%s\n' "#$pr" "$class" "$title" >> "$rowsfile"
  if [[ "$JSON" != "1" ]]; then
    printf "%-7s %-15s %s\n" "#$pr" "$class" "${title:0:60}"
  fi
done < "$prfile"

# Every percentage below goes through awk, never through $(( c * 100 / t )).
# Bash integer division truncates, so 7 of 40 printed as 17% instead of 17.5%
# and 1 of 40 as 2%, always downward. The number that suffers most is the
# beneficiary share, which a human reads against an adoption threshold, and the
# truncation also made it impossible for this tool to reproduce the worked
# example in playbook/01-assess-first.md (52.5%, 20.0%, 27.5%). The three
# sibling tools all format to one decimal; this is assess-test-weight.sh's
# idiom, LC_ALL=C included. The locale pin is load-bearing rather than
# decorative: under a comma-decimal locale a POSIX-mode awk prints "17,5", which
# no downstream reader parses as a number, and that has already flipped a
# verdict elsewhere in this repository.
pct_of() {
  LC_ALL=C awk -v c="$1" -v t="$2" 'BEGIN { printf "%.1f", (t > 0) ? (c * 100.0 / t) : 0 }'
}

count_unit=$((count_hub_affected + count_beneficiary + count_ci_only))
count_dropped=$((count_dropped_api + count_dropped_empty))
drop_rate=$(pct_of "$count_dropped" "$count_listed")

# --json emits the same data the human table and summary render from, for
# callers that parse the output (the assessment skill's agents). It shares the
# table's source of truth ($rowsfile, one row per listed PR) and the same
# pct_of percentages, so the two outputs cannot disagree on a number. Built with
# jq from TSV rather than hand-assembled, so PR titles containing quotes or
# backslashes are escaped correctly rather than producing invalid JSON.
#
# The summary's integer counts are passed as --argjson (plain integers, safe).
# The percentages (beneficiary_share, drop rate) are passed as --arg strings to
# preserve the one-decimal format pct_of produces, matching what the human line
# prints; a consumer reads them as the same value the table shows.
if [[ "$JSON" == "1" ]]; then
  ben_share=$(pct_of "$count_beneficiary" "$total")
  jq -n -c \
    --arg repo "$REPO" \
    --arg range "$RANGE" \
    --argjson limit "$LIMIT" \
    --rawfile prs /dev/stdin \
    --argjson listed "$count_listed" \
    --argjson classified "$total" \
    --argjson dr_total "$count_dropped" \
    --arg dr_rate "$drop_rate" \
    --argjson dr_api "$count_dropped_api" \
    --argjson dr_empty "$count_dropped_empty" \
    --argjson hub "$count_hub_affected" \
    --argjson ben "$count_beneficiary" \
    --argjson ci "$count_ci_only" \
    --argjson no_unit "$count_no_unit" \
    --argjson triggers "$count_unit" \
    --arg ben_share "$ben_share" '
      ($prs | rtrimstr("\n") | split("\n")
       | map(select(length > 0) | split("\t"))
       | map({pr:.[0], classification:.[1], title:.[2]})) as $p |
      {repo:$repo, range:$range, limit:$limit, prs:$p,
       summary:{listed:$listed, classified:$classified,
                dropped:{total:$dr_total, rate:$dr_rate, api:$dr_api, empty:$dr_empty},
                counts:{hub_affected:$hub, beneficiary:$ben, ci_only:$ci, no_unit:$no_unit},
                triggers_unit:$triggers, beneficiary_share:$ben_share}}
    ' <<<"$(cat "$rowsfile")"
  exit 0
fi

echo ""
echo "=== Summary ==="
echo "PRs listed:         $count_listed"
echo "PRs classified:     $total"
if [[ "$count_dropped" -gt 0 ]]; then
  echo "PRs dropped:        $count_dropped (${drop_rate}% of listed)"
  echo "  api failure:      $count_dropped_api (gh pr diff failed; rate limits retried, other errors not)"
  echo "  empty diff:       $count_dropped_empty (PR reported no changed files)"
fi
if [[ "$total" -gt 0 ]]; then
  echo "Triggers unit tests: $count_unit ($(pct_of "$count_unit" "$total")%)"
  echo "  Hub-affected:  $count_hub_affected ($(pct_of "$count_hub_affected" "$total")%, hub's dependency closure touched, its tests always run)"
  echo "  Beneficiary:   $count_beneficiary ($(pct_of "$count_beneficiary" "$total")%, java change outside hub closure: a skip tool could help here)"
  echo "  CI-only:       $count_ci_only ($(pct_of "$count_ci_only" "$total")%, workflow files only: most skip tools fall back to full build)"
  echo "No unit trigger:   $count_no_unit ($(pct_of "$count_no_unit" "$total")%, UI, docs, etc.)"
  echo ""
  if [[ "$(LC_ALL=C awk -v r="$drop_rate" -v w="$DROP_RATE_WARN_PCT" 'BEGIN { print (r > w) ? "warn" : "ok" }')" == "warn" ]]; then
    echo "!! ${drop_rate}% of listed PRs were dropped (threshold: ${DROP_RATE_WARN_PCT}%). The figure below is a"
    echo "!! share of the PRs that could be classified ($total), not of the $count_listed listed in the"
    echo "!! requested window. Re-run once the dropped PRs can be fetched before treating it as a ceiling."
    echo ""
  fi
  echo "Beneficiary share of classified: $(pct_of "$count_beneficiary" "$total")% -- this is the ceiling for"
  echo "module-level test-skipping techniques on this sample. Compare against the technique's"
  echo "implementation/maintenance cost before adopting."
else
  if [[ "$count_listed" -gt 0 ]]; then
    echo "No PRs could be classified: all $count_listed listed PRs were dropped. This is a data-collection"
    echo "failure, not a finding about the repo -- do not read it as a zero beneficiary share."
  else
    echo "No PRs found in range."
  fi
fi
