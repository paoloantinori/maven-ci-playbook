#!/usr/bin/env bash
# assess-test-weight.sh -- Per-module test-file distribution for a Maven reactor.
#
# Measurement #1 from playbook/01-assess-first.md: before adopting any
# affected-module-detection technique (Scalpel, GIB, custom path filters),
# find out where the test files actually live. If one module holds a large
# share of the reactor's test files, module-level test skipping has a low
# ceiling no matter how precise the change-detection is: that module's tests
# still run on most PRs that touch its (often large) dependency closure.
#
# Usage: ./assess-test-weight.sh <repo-root> [--hub-threshold PCT] [--sensitivity]
#
# <repo-root>     path to the root of the Maven reactor (must contain pom.xml)
# --hub-threshold percentage (default 40) above which a module is flagged as a
#                 "hub" in the summary. 40 is a heuristic starting point, not a
#                 derived or measured constant: see "Where the 40% default comes
#                 from" in playbook/01-assess-first.md, which publishes the
#                 nine-reactor distribution that failed to ground it.
# --sensitivity   also print the flagged set at a ladder of other thresholds, so
#                 a reactor sitting near the line can see that its verdict is
#                 the constant's rather than its own.
#
# Output: one row per top-level module directory (a directory immediately
# under repo-root that contains a pom.xml, OR one level deeper for repos that
# nest modules under a category directory like schema-util/avro) with its
# test-file count and share of the reactor total, sorted descending, plus a
# "<root>" row when the reactor root is itself a module with its own
# src/test/** (most Maven roots are pure aggregators and produce no such row).
# The root row is scoped to repo-root/src/test only, never a recursive walk,
# so it cannot double-count the child modules counted below it. Leaving it
# out would not merely drop a row: every SHARE is computed against the total,
# so a short denominator inflates every other module's share and can flip the
# hub verdict. A
# top-level module is any directory whose own pom.xml declares <packaging>
# other than a plain aggregator, but for aggregation purposes we simply walk
# every pom.xml-bearing directory and roll counts up to the shallowest
# ancestor that itself has a pom.xml and sits directly under repo-root or one
# level under a directory that is only ever an aggregator (no source of its
# own). See README section below for the exact rule.
#
# Counting rule: a "test file" is any file under a module's
# src/test/**/*.java, src/test/**/*.kt, or (for the module's aggregate) the
# same under any of its descendant modules that don't have their own
# top-level entry (e.g. schema-util/avro rolls up into schema-util). This
# keeps the tool generic across repos with flat module layouts (module/) and
# nested ones (category/module/).
set -euo pipefail

REPO_ROOT=""
HUB_THRESHOLD=40
SENSITIVITY=0
USAGE="Usage: $0 <repo-root> [--hub-threshold PCT] [--sensitivity]"

# Under `set -u` a bare "$2" on a flag given without a value dies with a raw
# "unbound variable" trace and no usage line. Check first so the user gets an
# actionable error instead of a shell diagnostic.
require_value() {
  if [[ -z "${2:-}" ]]; then
    echo "Error: $1 requires a value." >&2
    echo "$USAGE" >&2
    exit 1
  fi
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --hub-threshold)
      require_value "$@"
      HUB_THRESHOLD="$2"
      shift 2
      ;;
    --sensitivity)
      SENSITIVITY=1
      shift
      ;;
    -h|--help)
      grep '^#' "$0" | sed 's/^#//'
      exit 0
      ;;
    # Unknown options must be rejected, not absorbed by the positional branch
    # below. `--hub-threshhold 90` (one typo) would otherwise be swallowed as the
    # repo root, its 90 discarded as a surplus positional, and the run would
    # print a full hub verdict computed at the default 40 instead. That is the
    # same confident-wrong-answer failure the threshold validation above exists
    # to stop, reached through the flag name rather than the flag value.
    -*)
      echo "Error: unknown option: $1" >&2
      echo "$USAGE" >&2
      exit 1
      ;;
    *)
      if [[ -n "$REPO_ROOT" ]]; then
        echo "Error: unexpected extra argument: $1" >&2
        echo "$USAGE" >&2
        exit 1
      fi
      REPO_ROOT="$1"
      shift
      ;;
  esac
done

if [[ -z "$REPO_ROOT" ]]; then
  echo "$USAGE" >&2
  exit 1
fi

if [[ ! -f "$REPO_ROOT/pom.xml" ]]; then
  echo "Error: $REPO_ROOT/pom.xml not found. Point this at a Maven reactor root." >&2
  exit 1
fi

# The hub comparison below is an awk expression, `pct+0 > threshold+0`. A
# non-numeric threshold coerces to 0 there, so EVERY module clears it and the
# tool prints a confident, fully-formatted, entirely wrong structural verdict
# at exit 0. This tool's output is the first input to an adoption decision;
# failing loudly beats coercing silently.
if ! [[ "$HUB_THRESHOLD" =~ ^([0-9]+|[0-9]*\.[0-9]+)$ ]]; then
  echo "Error: --hub-threshold must be a number, got: $HUB_THRESHOLD" >&2
  exit 1
fi
if [[ "$(LC_ALL=C awk -v h="$HUB_THRESHOLD" 'BEGIN { print (h >= 0 && h <= 100) ? "ok" : "bad" }')" != "ok" ]]; then
  echo "Error: --hub-threshold must be between 0 and 100, got: $HUB_THRESHOLD" >&2
  exit 1
fi

REPO_ROOT="$(cd "$REPO_ROOT" && pwd)"

# Top-level module = any directory directly under repo-root that either
# contains its own pom.xml, or (for nested layouts) is a directory whose
# descendants -- at ANY depth, not just one level down -- contain pom.xml
# files, and the directory itself has no pom.xml of its own (a pure category
# folder, e.g. schema-util/, or serdes/, whose own modules are nested two
# levels deep as serdes/kafka/avro-serde/pom.xml). A depth-capped detection
# glob here would silently drop such categories entirely rather than
# undercount them -- there would be no row for them at all, not a low one.
tmpfile=$(mktemp)
trap 'rm -f "$tmpfile"' EXIT

# Count test files under one directory. Every count in this tool goes through
# here so the failure handling cannot drift between call sites.
#
# `find` exits non-zero when it cannot read a directory it was told to walk. The
# common real case is a container-run `mvn` leaving root-owned directories in a
# checkout the tool is then run against as a normal user. The old inline
# `$(find ... 2>/dev/null | wc -l)` handled that in the worst possible way:
# `2>/dev/null` swallowed find's message, `set -o pipefail` turned find's status
# into the pipeline's, and `set -e` killed the run, so the tool exited 1 having
# printed nothing at all and with no clue why. Adding `|| true` would be worse
# still: a partial walk undercounts, and since every SHARE is computed against
# the total, a short denominator inflates every other module's share and can flip
# the hub verdict. So this fails loudly, lets find's own diagnostic through, and
# names the consequence.
#
# The `exit 1` fires inside the command substitution's subshell, which makes the
# assignment at the call site non-zero, which `set -e` turns into a real exit.
# That only holds while the call sites stay bare `count=$(...)` assignments: a
# `local count=$(...)` would mask the status and let the run continue on a short
# count.
count_test_files() {
  local dir="$1" out
  if ! out=$(find "$dir" -path '*/target/*' -prune -o -type f \( -name '*.java' -o -name '*.kt' \) -path '*/src/test/*' -print); then
    echo "Error: cannot fully read $dir (see find's message above)." >&2
    echo "Refusing to report a short count: every SHARE here is a share of the" >&2
    echo "total, so missing files would skew every percentage and the hub verdict." >&2
    exit 1
  fi
  if [[ -z "$out" ]]; then
    echo 0
  else
    printf '%s\n' "$out" | wc -l
  fi
}

# A count's share of the total, as one decimal place. Every percentage in this
# tool goes through here so the LC_ALL=C pin has one home: the hub percentage is
# formatted here and re-parsed by awk for the threshold comparison, so the two
# ends must agree on the decimal separator, and a comma-decimal locale would
# otherwise flip a near-the-line verdict (see test-weight-numeric-locale.sh).
pct_of() {
  LC_ALL=C awk -v c="$1" -v t="$2" 'BEGIN { printf "%.1f", (t>0) ? (c*100.0/t) : 0 }'
}

# Count pom.xml files at or beneath a directory. A single module has exactly one
# pom (its own, or the one nested pom of a pure-category dir that rolls up a
# single member); an aggregate has many. This is the discriminator the hub loop
# uses to tell a summed row (a category over many modules) from a real module,
# and it works for BOTH classification branches: the pom-bearing branch (own pom
# plus nested poms) and the pure-category branch (nested poms only). The count
# goes through find unconditionally, without a -mindepth guard: a top-level dir
# that has its own pom.xml AND nested pOMs is exactly the Camel components/ shape
# the false-hub bug was measured on, and it must read as an aggregate here.
aggregate_pom_count() {
  local dir="$1"
  # This count feeds a diagnostic (the AGGREGATE verdict), not the load-bearing
  # denominator, so an unreadable subtree under-counts silently here rather than
  # failing the run: 2>/dev/null silences find's message and find exits 0 on a
  # partial walk, so a short count returns. That is the opposite policy from
  # count_test_files, which fails loudly because a short count there skews every
  # SHARE. The largest_member helper below uses the same silent policy for the
  # same reason.
  find "$dir" -name pom.xml -type f 2>/dev/null | wc -l
}

# The descendant pom-bearing directory under an aggregate dir whose own src/test
# holds the most test files. Used to report the largest member alongside the
# rolled-up share, so a maintainer can see whether a real module-level hub hides
# inside the sum. A "member" is a STRICT descendant pom-bearing directory -- the
# aggregate dir's own pom.xml (when it has one, the Camel components/ shape) is
# excluded, otherwise the aggregate itself would always win as its own largest
# member and the diagnostic would describe the sum, not a module. Each member's
# files are counted NON-recursively: a member is counted as a leaf module (its
# own src/test only), matching how a single module row is counted. Members that
# are themselves multi-module directories are not re-rolled here, which matches
# the leaf-module shape of every reactor this has been measured against (Camel
# components/*, Quarkus extensions/*/*). Ties resolve to the first member found
# in find's traversal order, which is acceptable: every tied member has the same
# share, and the diagnostic's point is that NO single member clears the
# threshold, not which one is named.
#
# Echoes "<rel-path>\t<count>": the largest member's path relative to the
# aggregate dir and its raw test-file count. The member MODULE count for the
# "across N modules" line is not returned here; the caller derives it from the
# pom count it already holds, since tracking it inside this function would
# duplicate work the caller has done.
largest_member() {
  local agg="$1" pom best_path="" best_count=-1 rel count
  while IFS= read -r pom; do
    local mdir
    mdir="$(dirname "$pom")"
    # Skip the aggregate dir's own pom: a member is a strict descendant.
    [[ "$mdir" == "$agg" ]] && continue
    # Non-recursive count (no -maxdepth flag needed: src/test is direct child
    # scope in the leaf shape, and a deeper find would re-roll nested members).
    # The find expression matches count_test_files' shape: target/ pruned,
    # *.java/*.kt under src/test. A member with zero readable test files counts
    # as 0 rather than failing the run.
    count=$(find "$mdir" -path '*/target/*' -prune -o -type f \( -name '*.java' -o -name '*.kt' \) -path '*/src/test/*' -print 2>/dev/null | wc -l)
    if [[ "$count" -gt "$best_count" ]]; then
      best_count="$count"
      # Path relative to the aggregate dir, so the diagnostic reads "comp-b"
      # or "foo/alpha" rather than an absolute or repo-rooted path.
      rel="${mdir#"$agg"/}"
      best_path="$rel"
    fi
  done < <(find "$agg" -name pom.xml -type f 2>/dev/null)
  printf '%s\t%s\n' "$best_path" "$best_count"
}

# The reactor root's own tests, if it is a module and not a pure aggregator.
# Scoped to $REPO_ROOT/src/test deliberately: a recursive walk from the root
# would re-count every child module's tests on top of the per-module rows
# below. Named "<root>" rather than the directory's basename because a basename
# ("registry", "app") reads as just another child module. The angle brackets are
# not a guarantee: "<root>" is a legal POSIX directory name, so a child module
# literally called that would still produce two identically labelled rows. That
# is implausible rather than impossible, and the counts stay correct either way.
#
# The -d guard is load-bearing, not defensive noise: most Maven roots are pure
# aggregators with no src/ at all, and `find` on a missing path exits non-zero.
# Without the guard count_test_files would treat that as an unreadable tree and
# abort the run on the majority of real reactors. Same family of find/pipefail
# interaction documented in playbook/01-assess-first.md's tooling note, which is
# why the count now goes through one helper instead of an inline pipeline.
if [[ -d "$REPO_ROOT/src/test" ]]; then
  root_count=$(count_test_files "$REPO_ROOT/src/test")
  if [[ "$root_count" -gt 0 ]]; then
    printf '%s\t%s\n' "<root>" "$root_count" >> "$tmpfile"
  fi
fi

for top in "$REPO_ROOT"/*/; do
  top="${top%/}"
  name="$(basename "$top")"
  # "src" is never a module directory: it is the root module's own source tree,
  # already counted in the <root> row above. Skipping it is load-bearing, not
  # tidiness. A repo that keeps fixture poms under src/test/resources (the
  # maven-plugin-testing-harness convention) makes src/ match the category-
  # directory branch below, and the root's own tests then land in BOTH the
  # <root> row and a bogus "src" row, inflating the denominator and suppressing
  # the hub verdict that the true counts would produce.
  [[ "$name" == target || "$name" == .git || "$name" == node_modules || "$name" == src ]] && continue
  [[ -d "$top" ]] || continue

  # A directory this user cannot traverse classifies as "not a module" below and
  # is dropped without a row: `[[ -f "$top/pom.xml" ]]` is false because the
  # stat cannot be done, and the category probe's `find` is silenced by its
  # 2>/dev/null. The module then vanishes from the table AND the denominator at
  # exit 0, which is the same wrong-total-with-a-confident-verdict failure that
  # count_test_files refuses to commit at the counting stage. Catch it here, at
  # the classification stage, where it would otherwise never reach that helper.
  if [[ ! -r "$top" || ! -x "$top" ]]; then
    echo "Error: cannot read $top, so it cannot be classified as a module." >&2
    echo "Refusing to report a total that silently omits it: the omission would" >&2
    echo "inflate every other module's SHARE and can flip the hub verdict." >&2
    exit 1
  fi

  if [[ -f "$top/pom.xml" ]]; then
    count=$(count_test_files "$top")
    printf '%s\t%s\n' "$name" "$count" >> "$tmpfile"
  elif [[ -n "$(find "$top" -name pom.xml -mindepth 2 -print -quit 2>/dev/null)" ]]; then
    # find -print -quit (not `find | grep -q .`): under `set -o pipefail`,
    # grep -q exiting on the first match closes the pipe while find is still
    # traversing, find gets SIGPIPE and returns non-zero, and pipefail turns
    # that into the pipeline's exit status -- so `find | grep -q .` here
    # deterministically evaluates false even when a pom.xml exists deeper in
    # the tree. -print -quit stops find itself after the first match, no pipe
    # involved, no false negative.
    # Pure category directory (no pom.xml of its own): roll up all
    # descendant modules under one row so e.g. schema-util/* doesn't
    # fragment into 13 near-zero rows.
    count=$(count_test_files "$top")
    printf '%s\t%s\n' "$name" "$count" >> "$tmpfile"
  fi
done

total=$(LC_ALL=C awk -F'\t' '{sum+=$2} END{print sum+0}' "$tmpfile")

if [[ "$total" -eq 0 ]]; then
  echo "No test files found under $REPO_ROOT. Check the layout assumptions in this script's header." >&2
  exit 1
fi

echo "Module test-file distribution for: $REPO_ROOT"
echo "Total test files: $total"
echo ""
printf "%-30s %8s %8s\n" "MODULE" "FILES" "SHARE"
printf '%s\n' "------------------------------------------------------------"

# LC_ALL=C on every awk here is load-bearing, not boilerplate. The percentage is
# produced by one awk as a string and fed back into another awk for the hub
# comparison, so both ends have to agree on the decimal separator. In a
# comma-decimal locale a POSIX-mode awk (gawk under POSIXLY_CORRECT, or another
# implementation whose default honours LC_NUMERIC) formats 33.3 as "33,3", which
# the comparison then coerces to 33: verified to silently flip a module at 33.3%
# from HUB to not-a-hub against a 33.2 threshold, at exit 0. Pinning the numeric
# locale makes the format independent of the environment the tool is run in.
sort -t $'\t' -k2 -nr "$tmpfile" | while IFS=$'\t' read -r name count; do
  pct=$(pct_of "$count" "$total")
  printf "%-30s %8s %7s%%\n" "$name" "$count" "$pct"
done

echo ""
echo "=== Hub detection (threshold: ${HUB_THRESHOLD}%) ==="
# A flagged top-level row can be either a real single module or a rolled-up
# category (a directory spanning many modules, counted recursively). The hub
# verdict -- "module-level skipping has a low ceiling" -- describes a single
# module's dependency closure, so emitting it for a sum describes something that
# does not exist and runs in the expensive direction: it tells a maintainer the
# ceiling is low when it may be high. Detect the aggregate shape here and emit a
# qualified AGGREGATE verdict plus the largest single member instead. The
# discriminator is pom count: a single module has exactly one pom.xml at/beneath
# it; an aggregate has many. This works for both classification branches (the
# pom-bearing branch counts its own pom plus nested, the pure-category branch
# counts nested only). The "<root>" row is the reactor root's own scoped
# src/test and is never a category, so it is never reclassified here.
sort -t $'\t' -k2 -nr "$tmpfile" | while IFS=$'\t' read -r name count; do
  pct=$(pct_of "$count" "$total")
  over=$(LC_ALL=C awk -v p="$pct" -v h="$HUB_THRESHOLD" 'BEGIN { print (p+0 > h+0) ? "1" : "0" }')
  [[ "$over" == "1" ]] || continue
  if [[ "$name" != "<root>" ]]; then
    top_dir="$REPO_ROOT/$name"
    pom_count=$(aggregate_pom_count "$top_dir")
    if [[ "$pom_count" -gt 1 ]]; then
      # Largest member: its own test-file count and its share of the reactor
      # total. largest_member returns "<rel-path>\t<count>" for the largest
      # strict-descendant member. The member MODULE count for the "across N
      # modules" line is derived from pom_count, which the caller already has:
      # it is pom_count minus one when the aggregate has its own pom (the
      # Camel components/ shape), else pom_count as-is (the pure-category
      # shape), because pom_count includes the aggregate's own pom in the
      # first case but not the second.
      IFS=$'\t' read -r member_path member_count <<< "$(largest_member "$top_dir")"
      if [[ -f "$top_dir/pom.xml" ]]; then
        member_n=$((pom_count - 1))
      else
        member_n="$pom_count"
      fi
      member_pct=$(pct_of "$member_count" "$total")
      echo "AGGREGATE: $name holds ${pct}% of test files across ${member_n} modules (> ${HUB_THRESHOLD}% threshold)."
      echo "  $name is a rolled-up category, not a single module, so this share is a SUM."
      echo "  largest member: ${member_path} holds ${member_pct}% (${member_count} of ${total} files)."
      echo "  No hub verdict is drawn: module-level skipping may still have a high ceiling here."
      continue
    fi
  fi
  echo "HUB: $name holds ${pct}% of test files (> ${HUB_THRESHOLD}% threshold)."
  echo "  Module-level affected-module detection has a low ceiling: any PR that"
  echo "  touches $name's dependency closure still runs most of the reactor's tests."
done

# Opt-in rather than always-on, because the goldens under tests/fixtures/maven
# pin this tool's stdout byte for byte and every reactor sits somewhere on this
# ladder. The reason it exists at all: 40 is a heuristic, and the measured
# distribution behind it (nine public reactors, published under "Where the 40%
# default comes from" in playbook/01-assess-first.md) has no gap anywhere near
# 40 to justify a cut there. Infinispan is the worked case, flagged at 40.1%
# (1202 of 2996 test files), clearing the line by 0.12 of a percentage point,
# under four test files out of nearly three thousand. A verdict that moves
# across this ladder is the constant's verdict, not the reactor's, and the
# report that quotes it should say so.
if [[ "$SENSITIVITY" == "1" ]]; then
  echo ""
  echo "=== Threshold sensitivity ==="
  echo "The ${HUB_THRESHOLD}% line is a heuristic starting point, not a derived or measured"
  echo "constant. If the flagged set below changes across this ladder, your hub verdict"
  echo "was decided by the threshold and not by your reactor's shape. See"
  echo "playbook/01-assess-first.md, Measurement 1."
  echo ""
  printf "%-11s %s\n" "THRESHOLD" "FLAGGED AS HUB"
  printf '%s\n' "------------------------------------------------------------"
  # The active threshold joins the fixed ladder so a non-default run still sees
  # its own row in place. LC_ALL=C on the sort for the same reason it is pinned
  # on every awk here: a fractional threshold sorts by a locale-dependent
  # decimal separator otherwise.
  while read -r thr; do
    flagged=""
    while IFS=$'\t' read -r name count; do
      pct=$(pct_of "$count" "$total")
      over=$(LC_ALL=C awk -v p="$pct" -v h="$thr" 'BEGIN { print (p+0 > h+0) ? "1" : "0" }')
      if [[ "$over" == "1" ]]; then
        # Label an aggregate so the ladder does not re-introduce the false-hub
        # reading silently: a reactor whose flagged set moves because a summed
        # row clears a lower threshold is still a sum, not a module hub. The
        # discriminator matches the hub loop above (pom count > 1, "<root>" is
        # never a category).
        label="$name"
        if [[ "$name" != "<root>" ]] && [[ "$(aggregate_pom_count "$REPO_ROOT/$name")" -gt 1 ]]; then
          label="$name (aggregate)"
        fi
        flagged="${flagged:+$flagged, }$label (${pct}%)"
      fi
    done < <(sort -t $'\t' -k2 -nr "$tmpfile")
    printf "%-11s %s\n" "${thr}%" "${flagged:-(none)}"
  done < <(printf '%s\n' 25 30 35 40 45 50 60 "$HUB_THRESHOLD" | LC_ALL=C sort -g -u)
fi
