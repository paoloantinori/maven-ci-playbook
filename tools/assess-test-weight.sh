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
# Usage: ./assess-test-weight.sh <repo-root> [--hub-threshold PCT]
#
# <repo-root>     path to the root of the Maven reactor (must contain pom.xml)
# --hub-threshold percentage (integer, default 40) above which a module is
#                 flagged as a "hub" in the summary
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

# Under `set -u` a bare "$2" on a flag given without a value dies with a raw
# "unbound variable" trace and no usage line. Check first so the user gets an
# actionable error instead of a shell diagnostic.
require_value() {
  if [[ -z "${2:-}" ]]; then
    echo "Error: $1 requires a value." >&2
    echo "Usage: $0 <repo-root> [--hub-threshold PCT]" >&2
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
    -h|--help)
      grep '^#' "$0" | sed 's/^#//'
      exit 0
      ;;
    *)
      if [[ -z "$REPO_ROOT" ]]; then
        REPO_ROOT="$1"
      fi
      shift
      ;;
  esac
done

if [[ -z "$REPO_ROOT" ]]; then
  echo "Usage: $0 <repo-root> [--hub-threshold PCT]" >&2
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
if [[ "$(awk -v h="$HUB_THRESHOLD" 'BEGIN { print (h >= 0 && h <= 100) ? "ok" : "bad" }')" != "ok" ]]; then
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

# The reactor root's own tests, if it is a module and not a pure aggregator.
# Scoped to $REPO_ROOT/src/test deliberately: a recursive walk from the root
# would re-count every child module's tests on top of the per-module rows
# below. Named "<root>" rather than the directory's basename so it can never
# collide with a real module row.
#
# The -d guard is load-bearing, not defensive noise: most Maven roots are pure
# aggregators with no src/ at all, and `find` on a missing path exits non-zero,
# which under this script's `set -o pipefail` propagates out of the `$( | wc )`
# pipeline and kills the whole run via `set -e`. Same family of find/pipefail
# interaction documented in playbook/01-assess-first.md's tooling note.
if [[ -d "$REPO_ROOT/src/test" ]]; then
  root_count=$(find "$REPO_ROOT/src/test" -path '*/target/*' -prune -o -type f \( -name '*.java' -o -name '*.kt' \) -print | wc -l)
  if [[ "$root_count" -gt 0 ]]; then
    printf '%s\t%s\n' "<root>" "$root_count" >> "$tmpfile"
  fi
fi

for top in "$REPO_ROOT"/*/; do
  top="${top%/}"
  name="$(basename "$top")"
  [[ "$name" == target || "$name" == .git || "$name" == node_modules ]] && continue
  [[ -d "$top" ]] || continue

  if [[ -f "$top/pom.xml" ]]; then
    count=$(find "$top" -path '*/target/*' -prune -o -type f \( -name '*.java' -o -name '*.kt' \) -path '*/src/test/*' -print 2>/dev/null | wc -l)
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
    count=$(find "$top" -path '*/target/*' -prune -o -type f \( -name '*.java' -o -name '*.kt' \) -path '*/src/test/*' -print 2>/dev/null | wc -l)
    printf '%s\t%s\n' "$name" "$count" >> "$tmpfile"
  fi
done

total=$(awk -F'\t' '{sum+=$2} END{print sum+0}' "$tmpfile")

if [[ "$total" -eq 0 ]]; then
  echo "No test files found under $REPO_ROOT. Check the layout assumptions in this script's header." >&2
  exit 1
fi

echo "Module test-file distribution for: $REPO_ROOT"
echo "Total test files: $total"
echo ""
printf "%-30s %8s %8s\n" "MODULE" "FILES" "SHARE"
printf '%s\n' "------------------------------------------------------------"

sort -t $'\t' -k2 -nr "$tmpfile" | while IFS=$'\t' read -r name count; do
  pct=$(awk -v c="$count" -v t="$total" 'BEGIN { printf "%.1f", (t>0) ? (c*100.0/t) : 0 }')
  printf "%-30s %8s %7s%%\n" "$name" "$count" "$pct"
done

echo ""
echo "=== Hub detection (threshold: ${HUB_THRESHOLD}%) ==="
sort -t $'\t' -k2 -nr "$tmpfile" | while IFS=$'\t' read -r name count; do
  pct=$(awk -v c="$count" -v t="$total" 'BEGIN { printf "%.1f", (t>0) ? (c*100.0/t) : 0 }')
  over=$(awk -v p="$pct" -v h="$HUB_THRESHOLD" 'BEGIN { print (p+0 > h+0) ? "1" : "0" }')
  if [[ "$over" == "1" ]]; then
    echo "HUB: $name holds ${pct}% of test files (> ${HUB_THRESHOLD}% threshold)."
    echo "  Module-level affected-module detection has a low ceiling: any PR that"
    echo "  touches $name's dependency closure still runs most of the reactor's tests."
  fi
done
