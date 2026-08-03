#!/usr/bin/env bash
# @help
# assess-dependency-closure.sh -- Hub module dependency closure for a Maven reactor.
#
# Measurement #2 from playbook/01-assess-first.md, and the input Measurement #3
# cannot run without. tools/assess-pr-mix.sh needs HUB_CLOSURE_PATTERNS, which
# until now had to be hand-derived from `mvn dependency:tree` output. That manual
# step is the method's weakest link: the easy failure is to copy the Apicurio
# example config, which measures nothing about the repo actually under
# assessment.
#
# It answers the three questions the playbook fixes for this measurement:
#   1. Which modules does the hub depend on at TEST scope, not just compile?
#   2. Does a build profile add modules the default reactor never builds?
#   3. What fraction of the reactor sits inside the hub's closure?
#
# Usage:
#   ./assess-dependency-closure.sh <repo-root> [--hub MODULE] [--profile SPEC]
#                                  [--hub-threshold PCT] [--mvn CMD]
#                                  [--keep-logs DIR] [--emit-config FILE]
#                                  [--json]
#
# <repo-root>       path to the root of the Maven reactor (must contain pom.xml)
# --hub MODULE      module directory, relative to repo-root, to treat as the hub
#                   (what `-pl` receives). Defaults to whatever
#                   tools/assess-test-weight.sh flags, so Measurements 1 and 2
#                   chain without a human copying a module name between them.
# --hub-threshold   forwarded to assess-test-weight.sh when --hub is not given
#                   (integer percent, default 40)
# --profile SPEC    a second reactor to diff the default one against. A bare
#                   name is passed as `-P<SPEC>`; a SPEC beginning with `-` is
#                   passed to Maven verbatim, which is how property-activated
#                   profiles are reached (e.g. `--profile -Dfull`).
# --mvn CMD         Maven command (default: ./mvnw at repo-root if executable,
#                   else mvn). May carry its own arguments.
# --keep-logs DIR   keep the raw Maven logs in DIR instead of a temp dir that is
#                   deleted on exit. The logs are the evidence for every number
#                   below; keep them when the output is going into a report.
# --emit-config FILE
#                   also write a tools/assess-pr-mix.sh config file, with
#                   HUB_CLOSURE_PATTERNS generated from the closure measured
#                   here instead of hand-transcribed out of the report. FILE may
#                   be `-`, which puts the config on stdout and moves the report
#                   to stderr, so `--emit-config - > my.conf` works. See "Config
#                   emission" below.
# --json            emit the report's data as JSON on stdout instead of the
#                   human report, for callers that parse the output. Same
#                   fields, same numbers, same source of truth (the parsed tree
#                   and reactor lists). The --emit-config path is unaffected:
#                   --json emits the report data, --emit-config emits the
#                   config file, and the two never share stdout.
#
# Output, in four parts, deliberately NOT collapsed into one list:
#   1. direct dependencies at compile-family scope (compile/provided/runtime)
#   2. direct dependencies at test scope
#   3. transitive-only members, with the hop count and the shortest path in
#   4. reactor size, the profile diff, and the closure as a fraction
# The playbook is explicit that flattening 1-3 together destroys the distinction
# that decides whether a one-hop pom edit changes the closure, and that a
# compile-scope-only read misses test-scope edges entirely. A test-scope
# dependency counts for every affected-module tool that walks the POM graph.
#
# Two pitfalls this tool handles for you, both documented in
# case-studies/dependency-analysis-quarkus.md:
#
#   * `-T1` is forced on every Maven invocation. A reactor whose
#     .mvn/maven.config sets `-T 1C` (Apicurio Registry's does) interleaves the
#     per-module console output of parallel threads, and ANY log-scraping
#     analysis of that output attributes dependencies to the wrong module. This
#     is silent: the run succeeds and the numbers are garbage.
#   * The reactor must build. If any Maven invocation fails, this tool refuses
#     to print a closure at all rather than printing the part it managed to
#     parse. A partial closure feeds a wrong HUB_CLOSURE_PATTERNS into
#     Measurement 3, which then produces a confident, fully-formatted, wrong
#     beneficiary percentage. That silent-wrong-answer path is the one this
#     playbook exists to close.
# @end
#
# Config emission (--emit-config):
#
# Measurement 3 needs the closure as a `grep -E` alternation in
# HUB_CLOSURE_PATTERNS. Transcribing it by hand is where this pipeline has
# actually gone wrong: the shipped example config claimed a whole module family
# was outside the hub's closure when four of its members are direct test-scope
# dependencies, and every unmatched member classifies as BENEFICIARY instead of
# HUB_AFFECTED, which inflates the one number the playbook uses to decide
# adoption. So the alternation is generated here, from the same tree the report
# above is printed from.
#
# The generated pattern is folded, not one branch per module: a directory
# collapses to `^dir/` only when EVERY reactor module below it is in the
# closure. A directory holding one module outside the closure is split into its
# safe children instead, because a blanket prefix there would mark PRs
# HUB_AFFECTED that a skip tool could genuinely skip. Both directions are
# checked before the config is written, against the reactor module list rather
# than by inspection: every closure member must match, and no module outside the
# closure may match unless it is an ancestor of closure members (an aggregator
# POM that parents them, which does reach them).
#
# JAVA_PATTERNS and CI_PATTERNS are NOT generated. Nothing in the dependency
# graph says what your CI chose to gate its jobs on, and inventing them measures
# nothing about the repo under assessment. They are emitted as placeholders that
# are deliberately invalid regexes, so assess-pr-mix.sh rejects the config until
# they are filled in from the repo's real path-filter block.
#
# Exit codes:
#   0  the closure is complete
#   1  refused: bad arguments, no hub, or the reactor does not build
#   2  the report printed but the tree is truncated. Maven prints "The POM for
#      X is missing" and carries on at exit 0, and everything below X is then
#      absent from the tree. The closure is a LOWER BOUND in that case, so the
#      exit code says so and a caller cannot mistake it for a finished answer.
#
# Closure membership is restricted to modules of this reactor. Third-party
# artifacts are counted and reported in aggregate but never listed: they cannot
# be "changed by a PR" in the sense Measurement 3 classifies.
#
# Hop counts come from the RESOLVED tree, the one Maven actually builds against.
# Maven's nearest-wins conflict resolution prints each artifact once, at its
# shortest path, so a module reachable both directly and via a longer chain is
# reported here as direct. That is the correct answer for affected-module
# analysis: the shortest path is the one that decides whether the hub is marked
# affected.
#
# Requires: bash, mvn (or the reactor's mvnw), python3.
set -euo pipefail

REPO_ROOT=""
HUB=""
HUB_THRESHOLD=40
PROFILE=""
MVN_CMD=""
KEEP_LOGS=""
EMIT_CONFIG=""
JSON=0

USAGE="Usage: $0 <repo-root> [--hub MODULE] [--profile SPEC] [--hub-threshold PCT] [--mvn CMD] [--keep-logs DIR] [--emit-config FILE] [--json]"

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
    --hub) require_value "$@"; HUB="$2"; shift 2 ;;
    --hub-threshold) require_value "$@"; HUB_THRESHOLD="$2"; shift 2 ;;
    --profile) require_value "$@"; PROFILE="$2"; shift 2 ;;
    --mvn) require_value "$@"; MVN_CMD="$2"; shift 2 ;;
    --keep-logs) require_value "$@"; KEEP_LOGS="$2"; shift 2 ;;
    --emit-config) require_value "$@"; EMIT_CONFIG="$2"; shift 2 ;;
    --json) JSON=1; shift ;;
    -h|--help)
      # Print only the @help..@end block, not every column-0 comment: this file
      # carries the longest header in the repo (config-emission folding rules,
      # hop-count arithmetic, Maven log-format parsing notes) that is valuable in
      # place but is not user help. The sentinels delimit what a reader typing -h
      # needs; everything else stays where it is.
      sed -n '/^# @help$/,/^# @end$/{/^# @/d;s/^# \?//;p}' "$0"
      exit 0
      ;;
    -*) echo "Unknown argument: $1" >&2; echo "$USAGE" >&2; exit 1 ;;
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

# Same reasoning as assess-test-weight.sh: a non-numeric threshold would be
# coerced to 0 downstream and flag every module as a hub. Reject it here rather
# than pass nonsense to the tool that actually does the flagging.
if ! [[ "$HUB_THRESHOLD" =~ ^([0-9]+|[0-9]*\.[0-9]+)$ ]]; then
  echo "Error: --hub-threshold must be a number, got: $HUB_THRESHOLD" >&2
  exit 1
fi

# Checked before the three Maven runs, not after them. Discovering an unwritable
# output path at the end of a multi-minute reactor build costs the whole build.
if [[ -n "$EMIT_CONFIG" && "$EMIT_CONFIG" != "-" ]]; then
  emit_dir="$(dirname -- "$EMIT_CONFIG")"
  if [[ ! -d "$emit_dir" ]]; then
    echo "Error: --emit-config directory does not exist: $emit_dir" >&2
    exit 1
  fi
  if [[ -e "$EMIT_CONFIG" ]]; then
    writable_target="$EMIT_CONFIG"
  else
    writable_target="$emit_dir"
  fi
  if [[ ! -w "$writable_target" ]]; then
    echo "Error: --emit-config path is not writable: $EMIT_CONFIG" >&2
    exit 1
  fi
fi

REPO_ROOT="$(cd "$REPO_ROOT" && pwd)"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# --- Maven command ------------------------------------------------------
if [[ -z "$MVN_CMD" ]]; then
  # Not word-split: an auto-detected wrapper path may contain spaces, and there
  # is nothing to split out of it anyway.
  if [[ -x "$REPO_ROOT/mvnw" ]]; then
    MVN=("$REPO_ROOT/mvnw")
  else
    MVN=(mvn)
  fi
else
  # An explicit --mvn may carry arguments ("mvn -s settings.xml"), so it is
  # word-split. A Maven path containing spaces has to be reached another way.
  read -r -a MVN <<< "$MVN_CMD"
fi
if ! command -v "${MVN[0]}" >/dev/null 2>&1 && [[ ! -x "${MVN[0]}" ]]; then
  echo "Error: Maven command not found or not executable: ${MVN[0]}" >&2
  echo "Pass one explicitly with --mvn CMD." >&2
  exit 1
fi

# -T1 is not a preference. See the header: without it, a reactor carrying
# `-T 1C` in .mvn/maven.config interleaves per-module output and every
# attribution parsed out of the log below is wrong, silently.
MVN_FLAGS=(-T1 -B)

# --- Profile argument ---------------------------------------------------
PROFILE_ARGS=()
if [[ -n "$PROFILE" ]]; then
  if [[ "$PROFILE" == -* ]]; then
    PROFILE_ARGS=("$PROFILE")
  else
    PROFILE_ARGS=("-P$PROFILE")
  fi
fi

# --- Hub module ---------------------------------------------------------
HUB_SOURCE=""
if [[ -n "$HUB" ]]; then
  HUB_SOURCE="--hub argument"
else
  weight_tool="$SCRIPT_DIR/assess-test-weight.sh"
  if [[ ! -x "$weight_tool" ]]; then
    echo "Error: --hub not given and $weight_tool is missing or not executable." >&2
    echo "Measurement 2 needs a hub module. Run Measurement 1 first, or pass --hub MODULE." >&2
    exit 1
  fi
  weight_out=""
  if ! weight_out=$("$weight_tool" "$REPO_ROOT" --hub-threshold "$HUB_THRESHOLD" 2>&1); then
    echo "Error: assess-test-weight.sh failed, so the hub module could not be determined." >&2
    printf '%s\n' "$weight_out" >&2
    exit 1
  fi
  mapfile -t hubs < <(printf '%s\n' "$weight_out" | sed -n 's/^HUB: \([^ ]*\) holds.*/\1/p')
  if [[ ${#hubs[@]} -eq 0 ]]; then
    echo "Error: assess-test-weight.sh flagged no hub at threshold ${HUB_THRESHOLD}%." >&2
    echo "That is itself a Measurement 1 result (tests are spread, no dominant module)." >&2
    echo "Pass --hub MODULE to measure a specific module's closure anyway." >&2
    exit 1
  fi
  if [[ ${#hubs[@]} -gt 1 ]]; then
    echo "Error: assess-test-weight.sh flagged ${#hubs[@]} hubs: ${hubs[*]}" >&2
    echo "Pick one with --hub MODULE rather than have this tool guess." >&2
    exit 1
  fi
  HUB="${hubs[0]}"
  HUB_SOURCE="assess-test-weight.sh (threshold ${HUB_THRESHOLD}%)"
fi

HUB="${HUB#./}"
HUB="${HUB%/}"

# assess-test-weight.sh rolls nested layouts up to a category directory
# (schema-util/, serdes/), and a category directory has no pom.xml of its own.
# `-pl schema-util` would fail inside Maven with a less obvious message, so say
# what is actually wrong.
if [[ ! -f "$REPO_ROOT/$HUB/pom.xml" ]]; then
  if [[ -d "$REPO_ROOT/$HUB" ]]; then
    echo "Error: $HUB has no pom.xml of its own, so it is not a Maven module." >&2
    echo "assess-test-weight.sh rolls nested layouts up to their category directory;" >&2
    echo "pass the actual module with --hub $HUB/<module>." >&2
  else
    echo "Error: hub module directory not found: $REPO_ROOT/$HUB" >&2
  fi
  exit 1
fi

# --- Log directory ------------------------------------------------------
if [[ -n "$KEEP_LOGS" ]]; then
  mkdir -p "$KEEP_LOGS"
  LOG_DIR="$(cd "$KEEP_LOGS" && pwd)"
else
  LOG_DIR=$(mktemp -d)
  trap 'rm -rf "$LOG_DIR"' EXIT
fi

DEFAULT_LOG="$LOG_DIR/reactor-default.log"
PROFILE_LOG="$LOG_DIR/reactor-profile.log"
TREE_LOG="$LOG_DIR/dependency-tree.log"

# Run Maven, and refuse to continue on failure. Printing a closure derived from
# a broken reactor is the exact failure mode this tool exists to prevent: the
# output looks complete, and Measurement 3 consumes it without knowing.
run_mvn() {
  local log="$1" label="$2"
  shift 2
  echo "Running: ${MVN[*]} ${MVN_FLAGS[*]} $*" >&2
  if (cd "$REPO_ROOT" && "${MVN[@]}" "${MVN_FLAGS[@]}" "$@") > "$log" 2>&1; then
    return 0
  fi
  echo "" >&2
  echo "Error: the reactor does not build. Refusing to report a closure." >&2
  echo "Failed step: $label" >&2
  echo "Command:     (cd $REPO_ROOT && ${MVN[*]} ${MVN_FLAGS[*]} $*)" >&2
  echo "" >&2
  echo "Last 25 lines of Maven output:" >&2
  tail -n 25 "$log" >&2
  echo "" >&2
  if [[ -n "$KEEP_LOGS" ]]; then
    echo "Full log: $log" >&2
  else
    echo "Re-run with --keep-logs DIR to retain the full log." >&2
  fi
  if [[ -n "$PROFILE" ]]; then
    echo "" >&2
    echo "The profile ${PROFILE_ARGS[*]} was active for this step. A profile can pull in a" >&2
    echo "dependency Maven cannot resolve from the reactor alone (a maven-plugin-typed" >&2
    echo "test dependency is the usual case, it must be installed first). Drop --profile" >&2
    echo "for the default-profile closure, or install the missing artifact and re-run." >&2
  fi
  echo "" >&2
  echo "A closure derived from a partially-built reactor would be silently short," >&2
  echo "and Measurement 3 would consume it as if it were complete." >&2
  exit 1
}

run_mvn "$DEFAULT_LOG" "default reactor module list" validate

if [[ -n "$PROFILE" ]]; then
  run_mvn "$PROFILE_LOG" "profile reactor module list (${PROFILE_ARGS[*]})" "${PROFILE_ARGS[@]}" validate
else
  PROFILE_LOG=""
fi

run_mvn "$TREE_LOG" "dependency tree for hub module '$HUB'" \
  "${PROFILE_ARGS[@]}" dependency:tree -Dscope=test -pl "$HUB" -am

python3 - "$REPO_ROOT" "$HUB" "$HUB_SOURCE" "${MVN[*]} ${MVN_FLAGS[*]}" \
         "${PROFILE_ARGS[*]}" "$DEFAULT_LOG" "$PROFILE_LOG" "$TREE_LOG" \
         "$EMIT_CONFIG" "$JSON" <<'PYEOF'
import json
import os
import re
import sys

(repo_root, hub, hub_source, mvn_desc, profile_args,
 default_log, profile_log, tree_log, emit_config, json_flag) = sys.argv[1:11]
emit_json = (json_flag == '1')
emitted_json = False

# The report is evidence and is never suppressed. When the config is going to
# stdout it moves to stderr instead, so that `--emit-config - > my.conf` yields a
# config file and not a config file with a report stapled to the top of it.
# --json suppresses the human report entirely (to /dev/null, not stderr): the
# contract is that --json emits ONLY JSON on stdout and nothing on stderr, so
# the report cannot be relocated there. The JSON itself is written to
# REAL_STDOUT at the end, from the same structures the report would have walked.
REAL_STDOUT = sys.stdout
if emit_config == '-':
    sys.stdout = sys.stderr
elif emit_json:
    sys.stdout = open(os.devnull, 'w')

BANNER = re.compile(r'^\[INFO\] -+< (\S+) >-+$')
BUILDING = re.compile(r'^\[INFO\] Building .*\[(\d+)/(\d+)\]\s*$')
FROM = re.compile(r'^\[INFO\]   from (.+/pom\.xml|pom\.xml)\s*$')
ORDER_ENTRY = re.compile(r'^\[INFO\] (\S.*?)\s+\[[a-zA-Z0-9-]+\]\s*$')
TREE_HEADER = re.compile(r'^\[INFO\] --- .*?:tree .*? @ (\S+) ---')
SECTION_END = re.compile(r'^\[INFO\] (---|BUILD |Reactor Summary)')
# Maven does not fail the build when it cannot read a dependency's POM. It
# prints this and carries on, and the subtree below that artifact is then
# missing from the tree without anything in the exit code saying so.
TRUNCATED = re.compile(r'^\[WARNING\] The POM for (\S+) is (missing|invalid)')


def die(msg):
    sys.stderr.write("Error: %s\n" % msg)
    sys.exit(1)


def read(path):
    with open(path, encoding='utf-8', errors='replace') as fh:
        return fh.read().splitlines()


def parse_reactor(lines, label):
    """Return (ordered [ga], {ga: module path}, build_order_count).

    The count comes from the 'Reactor Build Order' block, which is the literal
    artifact acceptance criterion #2 asks for. The identities and paths come
    from the per-module banners, because build-order entries are <name>
    elements and names are not guaranteed unique. The two are cross-checked.
    """
    order_count = None
    in_order = False
    counted = 0
    for line in lines:
        if line.startswith('[INFO] Reactor Build Order:'):
            in_order = True
            continue
        if in_order:
            if line.strip() == '[INFO]':
                if counted:
                    break
                continue
            if ORDER_ENTRY.match(line):
                counted += 1
                continue
            break
    if counted:
        order_count = counted

    gas, paths = [], {}
    pending = None
    declared_total = None
    for line in lines:
        m = BANNER.match(line)
        if m:
            pending = m.group(1)
            continue
        m = BUILDING.match(line)
        if m and pending:
            declared_total = int(m.group(2))
            continue
        m = FROM.match(line)
        if m and pending:
            if pending not in paths:
                gas.append(pending)
                path = m.group(1)
                paths[pending] = path[:-len('/pom.xml')] if path != 'pom.xml' else '.'
            pending = None

    if not gas:
        die("no module banners found in the %s log. Every number here is read out of\n"
            "       Maven's '---< groupId:artifactId >---' banner and the '  from <path>/pom.xml'\n"
            "       line under it, and this run printed neither. The usual causes are a --mvn\n"
            "       command carrying -q or --quiet, which suppresses both, and a Maven old\n"
            "       enough not to print the 'from' line." % label)

    if order_count is None:
        # A single-module reactor prints no build order block at all.
        if len(gas) == 1:
            order_count = 1
        else:
            die("could not find the 'Reactor Build Order' block in the %s log, so the\n"
                "       reactor module count would be an estimate. Refusing to guess." % label)

    if order_count != len(gas):
        die("%s log is inconsistent: Reactor Build Order lists %d modules but %d were\n"
            "       built. Parallel output interleaving is the usual cause; this tool forces\n"
            "       -T1, so check whether the build was interrupted." % (label, order_count, len(gas)))
    if declared_total is not None and declared_total != order_count:
        die("%s log is inconsistent: Reactor Build Order lists %d modules but Maven's own\n"
            "       [n/N] counter says %d." % (label, order_count, declared_total))
    return gas, paths, order_count


def parse_tree(lines, hub_ga):
    """Return [(depth, ga, scope, [path of artifactIds])] for the hub's tree."""
    start = None
    for i, line in enumerate(lines):
        m = TREE_HEADER.match(line)
        if m and m.group(1) == hub_ga.split(':')[1]:
            start = i + 1
            break
    if start is None:
        die("no dependency:tree section for '%s' in the tree log." % hub_ga)

    entries = []
    stack = []
    seen_root = False
    for line in lines[start:]:
        if SECTION_END.match(line):
            break
        if not line.startswith('[INFO] '):
            continue
        body = line[len('[INFO] '):]
        i = 0
        while i < len(body) and body[i] in '|+\\- ':
            i += 1
        coord = body[i:].strip()
        if coord.count(':') < 3:
            continue
        depth, prefix = i // 3, body[:i]
        if depth == 0 and prefix:
            continue
        parts = coord.split(':')
        ga = parts[0] + ':' + parts[1]
        scope = parts[-1] if len(parts) >= 5 else ''
        artifact = parts[1]
        if depth == 0:
            if seen_root:
                break
            seen_root = True
            stack = [artifact]
            continue
        if not seen_root:
            continue
        del stack[depth:]
        stack.append(artifact)
        entries.append((depth, ga, scope, list(stack)))
    if not seen_root:
        die("the dependency:tree section for '%s' had no root artifact line." % hub_ga)
    return entries


def table(rows, headers):
    widths = [len(h) for h in headers]
    for row in rows:
        for i, cell in enumerate(row):
            widths[i] = max(widths[i], len(cell))
    fmt = '  '.join('%-' + str(w) + 's' for w in widths)
    print((fmt % tuple(headers)).rstrip())
    print('-' * (sum(widths) + 2 * (len(widths) - 1)))
    for row in rows:
        print((fmt % tuple(row)).rstrip())


default_lines = read(default_log)
default_gas, default_paths, default_count = parse_reactor(default_lines, 'default reactor')

profile_gas, profile_paths, profile_count = [], {}, None
if profile_log:
    profile_gas, profile_paths, profile_count = parse_reactor(read(profile_log), 'profile reactor')

all_paths = dict(profile_paths)
all_paths.update(default_paths)

hub_ga = None
for ga, path in all_paths.items():
    if path == hub:
        hub_ga = ga
        break
if hub_ga is None:
    die("module '%s' is not part of this reactor (no module builds from %s/pom.xml).\n"
        "       It has a pom.xml but the root reactor never reaches it: check whether its\n"
        "       <module> entry sits inside a profile, and if so pass that profile." % (hub, hub))

tree_lines = read(tree_log)
entries = parse_tree(tree_lines, hub_ga)

truncated = sorted({m.group(1) for m in (TRUNCATED.match(ln) for ln in tree_lines) if m})

reactor_set = set(default_gas)
profile_only = set(profile_gas) - reactor_set

direct_scope, min_depth, min_path, third_party = {}, {}, {}, set()
for depth, ga, scope, path in entries:
    if ga == hub_ga:
        continue
    if ga not in reactor_set and ga not in profile_only:
        third_party.add(ga)
        continue
    if ga not in min_depth or depth < min_depth[ga]:
        min_depth[ga], min_path[ga], direct_scope[ga] = depth, path, scope

print("Dependency closure (Measurement 2) for hub module: %s" % hub)
print("Repo:        %s" % repo_root)
print("Hub:         %s  [%s]" % (hub_ga, hub_source))
print("Maven:       %s" % mvn_desc)
print("Tree:        dependency:tree -Dscope=test -pl %s -am%s"
      % (hub, (' ' + profile_args) if profile_args else ''))
print("")

if truncated:
    print("!! INCOMPLETE TREE. Maven could not read the POM of %d artifact(s) and carried on"
          % len(truncated))
    print("!! anyway, at exit 0. Everything below them is absent from the tree, so the")
    print("!! closure below is a LOWER BOUND, not the closure. Measurement 3 reads a short")
    print("!! closure as a high beneficiary share, so this cannot be left implicit:")
    for coord in truncated:
        print("!!   %s" % coord)
    print("!!")
    print("!! Two ways to clear it. Fix resolution (a missing POM is usually a repository or")
    print("!! offline-mode problem) and re-run. Or, when the cause is an upstream POM defect")
    print("!! you cannot fix, open each POM in your local repository and confirm none of its")
    print("!! dependencies can pull a module of THIS reactor back in. Record which one you")
    print("!! did in the assessment; the exit code stays 2 either way.")
    print("")

def by_path(ga):
    return all_paths.get(ga, ga)


direct_compile = sorted((g for g in min_depth if min_depth[g] == 1 and direct_scope[g] != 'test'),
                        key=by_path)
direct_test = sorted((g for g in min_depth if min_depth[g] == 1 and direct_scope[g] == 'test'),
                     key=by_path)
transitive = sorted((g for g in min_depth if min_depth[g] > 1),
                    key=lambda g: (min_depth[g], by_path(g)))


def label(ga):
    tag = '  (profile-only module)' if ga in profile_only else ''
    return all_paths.get(ga, '?') + tag


print("=== 1. Direct dependencies at compile-family scope (%d) ===" % len(direct_compile))
print("A one-hop pom edit in the hub changes this set. These are the modules an")
print("affected-module tool sees first when it walks the hub's POM.")
print("")
if direct_compile:
    table([(label(g), g.split(':')[1], direct_scope[g]) for g in direct_compile],
          ('MODULE PATH', 'ARTIFACT', 'SCOPE'))
else:
    print("(none)")
print("")

print("=== 2. Direct dependencies at TEST scope (%d) ===" % len(direct_test))
print("Invisible to a compile-scope-only read of the graph, and counted in full by")
print("every affected-module tool that walks the POM: a change here still runs the")
print("hub's tests.")
print("")
if direct_test:
    table([(label(g), g.split(':')[1], 'test') for g in direct_test],
          ('MODULE PATH', 'ARTIFACT', 'SCOPE'))
else:
    print("(none)")
print("")

print("=== 3. Transitive-only closure members (%d) ===" % len(transitive))
print("Not declared by the hub at all. HOPS is the number of POM edges between the hub")
print("and the module, so HOPS=2 means one intermediate module. Removing the hub's one")
print("direct edge into a family drops everything below it, which is the edit these hop")
print("counts price.")
print("")
if transitive:
    table([(str(min_depth[g]), label(g), direct_scope[g], ' -> '.join(min_path[g]))
           for g in transitive],
          ('HOPS', 'MODULE PATH', 'SCOPE', 'PATH FROM HUB'))
else:
    print("(none)")
print("")

print("=== 4. Reactor size and closure fraction ===")
print("%s%d modules  (counted from Reactor Build Order)"
      % ('Default reactor:'.ljust(20), default_count))
if profile_count is not None:
    print("%s%d modules  (counted from Reactor Build Order)"
          % (('With %s:' % profile_args).ljust(20), profile_count))
    added = [g for g in profile_gas if g not in reactor_set]
    removed = [g for g in default_gas if g not in set(profile_gas)]
    print("")
    if added:
        print("  %s adds %d module(s) the default reactor never builds:" % (profile_args, len(added)))
        table([(profile_paths.get(g, '?'), g) for g in added], ('MODULE PATH', 'ARTIFACT'))
    else:
        print("  %s adds no modules to the default reactor." % profile_args)
    if removed:
        print("")
        print("  %s REMOVES %d module(s) present in the default reactor:" % (profile_args, len(removed)))
        table([(default_paths.get(g, '?'), g) for g in removed], ('MODULE PATH', 'ARTIFACT'))
else:
    print("")
    print("  No --profile given. A profile-gated <module> entry, or a profile-gated")
    print("  <dependency>, would be invisible in the numbers above. Re-run with")
    print("  --profile SPEC to price that difference instead of assuming it is zero.")
print("")

# The tree was resolved with the profile active when one was given, so the
# reactor it was resolved in is the honest denominator. The default-reactor
# figure is printed alongside it because CI usually runs both shapes, and the
# two fractions are not interchangeable.
closure = len(min_depth) + 1
in_default = sum(1 for g in min_depth if g in reactor_set) + (1 if hub_ga in reactor_set else 0)
print("Closure members: %d  (%d dependencies + the hub itself)" % (closure, len(min_depth)))
width = len('Closure as a fraction of the default reactor:') + 2
if profile_count is not None:
    print("Resolved with %s active." % profile_args)
    print("%s%d/%d = %.1f%%"
          % (('Closure as a fraction of the %s reactor:' % profile_args).ljust(width),
             closure, profile_count, 100.0 * closure / profile_count))
print("%s%d/%d = %.1f%%"
      % ('Closure as a fraction of the default reactor:'.ljust(width),
         in_default, default_count,
         100.0 * in_default / default_count if default_count else 0.0))
if profile_count is not None and in_default != closure:
    print("  (%d closure member(s) exist only under %s)" % (closure - in_default, profile_args))
print("Third-party (non-reactor) artifacts in the tree, not counted above: %d" % len(third_party))
print("")

reactor_gas = profile_gas if profile_count is not None else default_gas
outside = [g for g in reactor_gas if g != hub_ga and g not in min_depth]
print("Reactor modules OUTSIDE the hub's closure (%d of %d). This is the whole population"
      % (len(outside), len(reactor_gas)))
print("a module-level skip technique can ever help on; Measurement 3 tells you how often")
print("real PRs actually land in it:")
table([(all_paths.get(g, '?'), g) for g in outside], ('MODULE PATH', 'ARTIFACT'))

# --- JSON emission ------------------------------------------------------
# --json emits the same data the human report above renders from, for callers
# that parse the output (the assessment skill's agents). It shares the report's
# source of truth (the parsed tree and reactor lists) and is built with
# json.dumps from the Python structures the report just walked, so the two
# outputs cannot disagree on a number. The --emit-config path is independent:
# --json emits the report data, --emit-config emits the config file, and when
# both are given the JSON is the stdout artifact and the config goes to its file
# (or to stderr when FILE is `-`).
if emit_json:
    def member_path(ga):
        return all_paths.get(ga, ga)

    doc = {
        'hub_module': hub,
        'hub_ga': hub_ga,
        'default_reactor_modules': default_count,
        'closure_size': closure,
        'direct_compile': [
            {'path': member_path(g), 'artifact': g.split(':')[1], 'scope': direct_scope[g]}
            for g in direct_compile
        ],
        'direct_test': [
            {'path': member_path(g), 'artifact': g.split(':')[1], 'scope': 'test'}
            for g in direct_test
        ],
        'transitive': [
            {'hops': min_depth[g], 'path': member_path(g),
             'artifact': g.split(':')[1], 'scope': direct_scope[g],
             'path_from_hub': ' -> '.join(min_path[g])}
            for g in transitive
        ],
        'closure_fraction_of_default_reactor': {
            'members': in_default, 'total': default_count,
            'percent': ('%.1f' % (100.0 * in_default / default_count
                                  if default_count else 0.0)),
        },
        'third_party_artifacts': len(third_party),
        'truncated': bool(truncated),
    }
    if profile_count is not None:
        doc['profile_reactor_modules'] = profile_count
        doc['closure_fraction_of_profile_reactor'] = {
            'members': closure, 'total': profile_count,
            'percent': ('%.1f' % (100.0 * closure / profile_count
                                  if profile_count else 0.0)),
        }
    REAL_STDOUT.write(json.dumps(doc))
    REAL_STDOUT.write('\n')
    # Do not exit yet if a config was also requested: --json --emit-config
    # together writes the JSON to stdout (above) AND the config to its file
    # (the emit_config block far below). Exiting here would skip the config,
    # which is how the run-all driver threads Measurement 2 into Measurement 3.
    # The human report between here and there prints to the /dev/null stdout
    # set up above, so it is harmlessly discarded either way.
    if not emit_config:
        sys.exit(0 if not truncated else 2)
    emitted_json = True

# --- Config emission ----------------------------------------------------
# Turns the closure printed above into an assess-pr-mix.sh config. The shell
# header's "Config emission" block states why the folding rule is what it is and
# why JAVA_PATTERNS/CI_PATTERNS are not generated.

RE_META = re.compile(r'([.^$*+?()\[\]{}|\\])')


def norm(path):
    """Reactor-relative module path, with the reactor root as ''."""
    return '' if path in ('.', '') else path.rstrip('/')


def in_dir(prefix, path):
    """path is prefix itself or lies below it."""
    if not prefix:
        return True
    return path == prefix or path.startswith(prefix + '/')


def below_dir(prefix, path):
    return path != prefix and in_dir(prefix, path)


def dir_pattern(prefix):
    return '^%s/' % RE_META.sub(r'\\\1', prefix)


def pom_pattern(prefix):
    if not prefix:
        return r'^pom\.xml$'
    return r'^%s/pom\.xml$' % RE_META.sub(r'\\\1', prefix)


def build_patterns(members, outside_paths, module_paths):
    """Fold the closure into (pattern, covered members, note) triples.

    A directory collapses to `^dir/` only when every reactor module below it is
    a closure member. One module outside the closure below it and the directory
    is split into its children instead: `serdes/nats/avro-serde` sitting outside
    is exactly why a blanket `serdes/` would be wrong. The reactor root never
    folds (it would produce a pattern matching the entire repository); its POM is
    emitted on its own, because a change to the parent POM reaches every module
    that inherits from it.
    """
    patterns = []

    def child_dirs(prefix):
        head = (prefix + '/') if prefix else ''
        seen = []
        for path in module_paths:
            if not below_dir(prefix, path):
                continue
            child = head + path[len(head):].split('/')[0]
            if child not in seen:
                seen.append(child)
        return sorted(seen)

    def walk(prefix):
        covered = sorted(p for p in members if in_dir(prefix, p))
        if not covered:
            return
        strays = sorted(p for p in outside_paths if below_dir(prefix, p))
        if not strays and prefix:
            note = ''
            if prefix in outside_paths:
                note = ('%s is itself a reactor module outside the closure, and an ancestor '
                        'of every member below it. Folded in deliberately: it can only be an '
                        'aggregator/parent POM, and a change to it reaches those members.'
                        % prefix)
            patterns.append((dir_pattern(prefix), covered, note))
            return
        if prefix in module_paths and any(below_dir(prefix, p) for p in members):
            if prefix in members:
                note = ('%s is a closure member that is ALSO an ancestor of modules outside '
                        'the closure, so only its POM can be matched without over-matching '
                        'them. Files it owns outside pom.xml are not covered; check whether '
                        'it has any.' % prefix)
                own = [prefix]
            else:
                note = ('not a closure member. Its POM is the parent of the %d member(s) '
                        'below it, so a change to it reaches them.'
                        % sum(1 for p in members if below_dir(prefix, p)))
                own = []
            patterns.append((pom_pattern(prefix), own, note))
        for child in child_dirs(prefix):
            walk(child)

    walk('')
    return patterns


def verify_patterns(patterns, members, outside_paths):
    """Prove the alternation before writing it, in both directions.

    An unmatched closure member classifies as BENEFICIARY instead of
    HUB_AFFECTED and inflates the ceiling Measurement 3 reports; a matched
    non-member deflates it. Neither is visible in assess-pr-mix.sh's output, so
    both are checked here rather than left to review.
    """
    combined = re.compile('|'.join(p for p, _, _ in patterns))
    for path in sorted(members):
        probe = ('%s/pom.xml' % path) if path else 'pom.xml'
        if not combined.search(probe):
            die("generated HUB_CLOSURE_PATTERNS does not match closure member '%s'.\n"
                "       Refusing to write a config that would classify it as BENEFICIARY."
                % (path or '.'))
    matched_outside = []
    for path in sorted(outside_paths):
        probe = ('%s/pom.xml' % path) if path else 'pom.xml'
        if not combined.search(probe):
            continue
        # An ancestor of closure members is allowed to match: its POM parents
        # them, so a change to it does reach them. Anything else is an
        # over-match and the config does not get written.
        if not any(below_dir(path, m) for m in members):
            die("generated HUB_CLOSURE_PATTERNS matches '%s', which is OUTSIDE the closure.\n"
                "       Refusing to write a config that would over-match it." % (path or '.'))
        matched_outside.append(path)
    return matched_outside


def wrap(prefix, text, width=78):
    """Word-wrap TEXT into comment lines, each carrying PREFIX."""
    out, line = [], None
    for word in text.split():
        if line is None:
            line = prefix + word
        elif len(line) + 1 + len(word) <= width:
            line += ' ' + word
        else:
            out.append(line)
            line = prefix + word
    if line is not None:
        out.append(line)
    return out


if emit_config:
    hub_path = norm(hub)
    all_reactor_gas = list(dict.fromkeys(list(default_gas) + list(profile_gas)))
    member_gas = set(min_depth) | {hub_ga}

    members = {hub_path: ('hub', '', 0, '')}
    for ga in min_depth:
        p = norm(all_paths.get(ga, ga))
        kind = 'direct' if min_depth[ga] == 1 else 'transitive'
        members[p] = (kind, direct_scope[ga] or 'compile', min_depth[ga],
                      ' -> '.join(min_path[ga]))

    # Two artifacts resolving to one module path would silently drop a member
    # from the dict, and a dropped member is an unmatched member.
    if len(members) != closure:
        die("%d closure members collapsed to %d distinct module paths. Two artifacts\n"
            "       appear to build from one directory; refusing to emit a config that\n"
            "       would lose one of them." % (closure, len(members)))

    outside_paths = sorted({norm(all_paths.get(g, g))
                            for g in all_reactor_gas if g not in member_gas})
    module_paths = sorted({norm(all_paths.get(g, g)) for g in all_reactor_gas} | set(members))

    for path in list(members) + outside_paths:
        if "'" in path:
            die("module path %r contains a single quote, which cannot be written into a\n"
                "       single-quoted config value. Refusing to emit a config." % path)

    patterns = build_patterns(members, set(outside_paths), set(module_paths))
    ancestors = verify_patterns(patterns, members, set(outside_paths))
    alternation = '|'.join(p for p, _, _ in patterns)

    C = []
    C.append("# assess-pr-mix.sh config, generated by tools/assess-dependency-closure.sh.")
    C.append("#")
    C += wrap("# ", "HUB_CLOSURE_PATTERNS below is DERIVED from a measured dependency tree, "
                    "not transcribed from one by hand. Transcription is where this step has "
                    "actually gone wrong before: a family wrongly called 'outside the "
                    "closure' leaves every one of its modules classifying as BENEFICIARY "
                    "instead of HUB_AFFECTED, which inflates the beneficiary ceiling, and "
                    "that ceiling is the number the playbook uses to decide adoption. "
                    "Regenerate this file rather than editing the pattern.")
    C.append("#")
    C.append("# Repo:     %s" % repo_root)
    C.append("# Hub:      %s  (%s)  [%s]" % (hub, hub_ga, hub_source))
    C.append("# Maven:    %s" % mvn_desc)
    C.append("# Tree:     dependency:tree -Dscope=test -pl %s -am%s"
             % (hub, (' ' + profile_args) if profile_args else ''))
    C.append("# Reactor:  %d modules in the default reactor" % default_count)
    C.append("# Closure:  %d members (%d dependencies + the hub), %d/%d = %.1f%% of it"
             % (closure, closure - 1, in_default, default_count,
                100.0 * in_default / default_count if default_count else 0.0))
    C.append("#")
    C.append("# Regenerate with:")
    C.append("#   tools/assess-dependency-closure.sh %s --hub %s%s --emit-config <this file>"
             % (repo_root, hub, (' --profile ' + profile_args) if profile_args else ''))

    if truncated:
        C.append("#")
        C.append("# !! GENERATED FROM AN INCOMPLETE TREE. Maven could not read the POM of")
        C.append("# !! %d artifact(s) and carried on at exit 0, so everything below them is" % len(truncated))
        C.append("# !! absent from the tree and this closure is a LOWER BOUND:")
        for coord in truncated:
            C.append("# !!   %s" % coord)
        C += wrap("# !! ", "A short closure biases Measurement 3 the dangerous way: the "
                           "members it lost classify as BENEFICIARY and raise the ceiling. "
                           "Either fix resolution and regenerate, or open each POM above in "
                           "your local repository, confirm none of its dependencies can pull "
                           "a module of this reactor back in, and record which check you did "
                           "next to this block before using the config.")

    C.append("")
    C.append("# " + "-" * 74)
    C.append("# JAVA_PATTERNS and CI_PATTERNS: NOT GENERATED. Fill both in by hand.")
    C.append("#")
    C += wrap("# ", "They have to come from this repo's real CI path filters, the "
                    "dorny/paths-filter block (or equivalent) that already gates its jobs. "
                    "Nothing in the dependency graph says what CI chose to gate on, so a "
                    "generated guess would measure nothing about this repo, and measuring "
                    "the CI you actually run is the entire point of Measurement 3. Copy the "
                    "filter that triggers the unit-test job(s) into JAVA_PATTERNS and the "
                    "one covering CI/workflow-only changes into CI_PATTERNS, as grep -E "
                    "alternations of repo-relative paths.")
    C.append("#")
    C += wrap("# ", "Left as they are, both values are deliberately INVALID regexes. "
                    "assess-pr-mix.sh validates every pattern against grep before it "
                    "classifies anything, so it refuses this config outright instead of "
                    "reporting a beneficiary share computed against a placeholder.")
    C.append("JAVA_PATTERNS='(FILL-ME-IN-from-this-repos-real-java-path-filter'")
    C.append("CI_PATTERNS='(FILL-ME-IN-from-this-repos-real-ci-path-filter'")
    C.append("")
    C.append("# " + "-" * 74)
    C.append("# HUB_CLOSURE_PATTERNS: generated. %d pattern(s) covering all %d closure"
             % (len(patterns), len(members)))
    C.append("# members (%d dependencies + the hub itself)." % (len(members) - 1))
    C.append("#")
    C += wrap("# ", "A directory collapses to one pattern only where every reactor module "
                    "below it is in the closure. Where it is not, the directory is split "
                    "into the children that are, so the pattern trades neither an "
                    "under-match (a member missed, ceiling inflated) nor an over-match (a "
                    "non-member caught, ceiling deflated). Both directions were checked "
                    "against the reactor module list before this file was written.")
    C.append("#")
    C.append("# Provenance per member: DIRECT means the hub's own POM declares it, so a")
    C.append("# one-hop edit to the hub changes it; TRANSITIVE means it arrives through")
    C.append("# another module, at the hop count shown.")
    for pat, cov, note in patterns:
        C.append("#")
        C.append("#   %s" % pat)
        if note:
            C += wrap("#       ", note)
        for path in cov:
            kind, scope, hops, chain = members[path]
            if kind == 'hub':
                C.append("#     %-38s the hub module itself" % (path or '.'))
            elif kind == 'direct':
                C.append("#     %-38s DIRECT, %s scope, 1 hop" % (path, scope))
            else:
                C.append("#     %-38s TRANSITIVE, %s scope, %d hops" % (path, scope, hops))
                C.append("#     %-38s   via %s" % ('', chain))
    C.append("#")
    C.append("# The %d reactor module(s) OUTSIDE the closure. None of them matches the"
             % len(outside_paths))
    C.append("# alternation above, except the ancestors marked below, which are matched")
    C.append("# on purpose because a change to them reaches members underneath:")
    for path in outside_paths:
        tag = '   <- matched, ancestor of closure members' if path in ancestors else ''
        C.append("#   %s%s" % (path or '.', tag))
    C.append("HUB_CLOSURE_PATTERNS='%s'" % alternation)

    text = '\n'.join(C) + '\n'
    if emit_config == '-':
        REAL_STDOUT.write(text)
    else:
        try:
            with open(emit_config, 'w', encoding='utf-8') as fh:
                fh.write(text)
        except OSError as exc:
            die("could not write the config to %s: %s" % (emit_config, exc))
        print("")
        print("Config written to %s (%d closure pattern(s), %d member(s) covered)."
              % (emit_config, len(patterns), len(members)))
        print("Fill in JAVA_PATTERNS and CI_PATTERNS from this repo's CI path filters before")
        print("passing it to assess-pr-mix.sh; it refuses the placeholders.")

if truncated:
    print("")
    print("!! Repeat of the warning above: %d artifact POM(s) could not be read, so this"
          % len(truncated))
    print("!! closure is a lower bound. Exiting 2 so nothing consumes it as final.")
    sys.exit(2)
PYEOF
