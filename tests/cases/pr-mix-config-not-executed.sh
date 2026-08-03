#!/usr/bin/env bash
# TASK-21: assess-pr-mix.sh used to load its config with `source "$CONFIG"`,
# which runs the whole file as bash with the invoking user's privileges. The
# file's actual content is three assignments of grep -E alternations, so it never
# needed a shell interpreter, and this repository actively hands out a starting
# config (tools/pr-mix-config.example.conf) for people to copy and edit. A config
# that arrives from anywhere but the reader's own hands, a pull request being the
# obvious case, was arbitrary code execution.
#
# The two forms behave differently now and both are pinned, because the
# difference is the point:
#
#   a bare command line   -> a hard error naming the line, exit 1, nothing run
#   $(...) inside a value -> kept as literal text, the run completes at exit 0
#
# Under `source` both executed. The canary file is the evidence: it is created by
# the config if and only if the config was interpreted.
#
# Configs are written at run time rather than committed as fixtures because each
# needs an absolute path to a canary in this case's own scratch directory. A
# committed one would have to name a fixed path, which is exactly the thing a
# test must not create outside its own tmpdir.

# shellcheck source=../lib/assert.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"

# shellcheck source=../lib/gh-stub.sh
. "$TESTS_DIR/lib/gh-stub.sh"

# --- 1. a bare command in the config is an error, not a command ----------
canary_cmd="$TEST_TMP/canary-command"
cat >"$TEST_TMP/command.conf" <<EOF
JAVA_PATTERNS='app/|core/|serdes/'
CI_PATTERNS='\.github/workflows/'
touch "$canary_cmd"
HUB_CLOSURE_PATTERNS='app/|core/'
EOF

gh_stub_activate pr-mix-basic || exit 1
run "$TOOLS_DIR/assess-pr-mix.sh" --repo owner/name --config "$TEST_TMP/command.conf" --since 2026-07-01
gh_stub_deactivate

assert_status 1 "a config line that is not an assignment exits 1"
assert_not_exists "$canary_cmd" "and the command in it never ran"
assert_contains "$RUN_ERR" "not a KEY=VALUE assignment" "stderr says what is wrong with the line"
assert_contains "$RUN_ERR" "line 3" "and which line it was"
assert_empty "$RUN_OUT" "nothing is classified from a config that could not be read"

# --- 2. a command substitution inside a value stays literal --------------
# The old loader expanded this at assignment time, ran the touch, and left
# JAVA_PATTERNS as "app/|". The parser keeps the text verbatim, where '$' is an
# ordinary character to grep -E and the whole thing is a valid two-branch
# alternation, so the run completes normally and PR 101 still classifies.
canary_subst="$TEST_TMP/canary-subst"
cat >"$TEST_TMP/subst.conf" <<EOF
JAVA_PATTERNS="app/|\$(touch $canary_subst)"
CI_PATTERNS='\.github/workflows/'
HUB_CLOSURE_PATTERNS='app/|core/'
EOF

gh_stub_activate pr-mix-basic || exit 1
run "$TOOLS_DIR/assess-pr-mix.sh" --repo owner/name --config "$TEST_TMP/subst.conf" --since 2026-07-01
gh_stub_deactivate

assert_status 0 "a value containing \$(...) is accepted as text"
assert_not_exists "$canary_subst" "and the substitution is never executed"
assert_contains "$RUN_OUT" "#101    HUB_AFFECTED" "the literal alternation still matches app/ and classifies PR 101"

# --- 3. a key the tool does not know is an error, not a no-op ------------
# Under `source` a mistyped key was simply a variable nobody read, and the only
# symptom was the generic "must set JAVA_PATTERNS" message, which says nothing
# about the file having contained something.
cat >"$TEST_TMP/typo.conf" <<'EOF'
JAVA_PATTERN='app/|core/'
CI_PATTERNS='\.github/workflows/'
HUB_CLOSURE_PATTERNS='app/|core/'
EOF

gh_stub_activate pr-mix-basic || exit 1
run "$TOOLS_DIR/assess-pr-mix.sh" --repo owner/name --config "$TEST_TMP/typo.conf" --since 2026-07-01
gh_stub_deactivate

assert_status 1 "a mistyped config key exits 1"
assert_contains "$RUN_ERR" "unrecognised key 'JAVA_PATTERN'" "naming the key that was not understood"
assert_contains "$RUN_ERR" "line 1" "and the line it was on"
