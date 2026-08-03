# Security

This repository publishes documentation and five bash assessment tools that a
reader runs, by hand, against a Maven repository they already have access to.
There is no service, no daemon, no package and no released binary, so "security"
here means one thing above all: what happens on your machine and to your GitHub
credentials when you run something out of `tools/`.

## Reporting a vulnerability

<!-- TODO(maintainer): THIS SECTION IS A PLACEHOLDER AND MUST BE REPLACED BEFORE
     THE REPOSITORY IS MADE PUBLIC. No disclosure contact has been decided yet.
     Replace the paragraph below with the chosen channel, then update the
     matching paragraph at the end of CONTRIBUTING.md, which points here. The
     two candidate channels are a monitored email address, or GitHub Security
     Advisories, whose "Report a vulnerability" button appears under the
     Security tab only after private vulnerability reporting is enabled in the
     repository settings. Do not leave this file claiming a channel that does
     not exist. -->

**There is no private disclosure channel yet.** No security contact has been
published for this repository, and private vulnerability reporting has not been
enabled, so there is currently nothing to point you at that is not a public
issue tracker. This is stated plainly rather than papered over with an address
nobody reads.

Until that is fixed, please open a normal issue on the repository. Weigh that
against what you found: everything here runs locally on the reporter's own
machine, so a defect in these scripts is not a live exploitable service, but a
public issue is still a public issue. If what you have is severe enough that
disclosing it in the open is the wrong move, say so in an issue without the
details and ask for a private channel to be set up.

## What the tools actually do

Each claim below is checked, not assumed. The commands that reproduce the checks
are in the next section.

**They read GitHub, they never write to it.** Across all five tools plus the
shared `tools/lib/gh-runs.sh`, four distinct `gh` subcommands appear, across
five call sites:

| Command | Where | What it reads |
| --- | --- | --- |
| `gh pr list --repo R --state merged --limit N --search ... --json number,title` | `tools/assess-pr-mix.sh` | merged PR numbers and titles |
| `gh pr diff <n> --repo R --name-only` | `tools/assess-pr-mix.sh` | one PR's changed-file paths |
| `gh run list --repo R --workflow W --limit N --json databaseId,conclusion` | `tools/lib/gh-runs.sh` | workflow run ids and conclusions |
| `gh run view <id> --repo R --json jobs --jq ...` | `tools/lib/gh-runs.sh` | one run's job names, timestamps, conclusions |

The security-relevant count is the four distinct subcommands (the API surface is
four read-only verbs), not the five call sites; `gh run view` is issued from two
places in `gh-runs.sh` for two different shapes of run. Which number a reader
caries away matters less than that the file no longer ships a figure its own
reproduction command refutes, which is what the earlier wording did.

`tools/lib/gh-runs.sh` is what `tools/assess-job-timings.sh` and
`tools/assess-experiment-accuracy.sh` both use, so those two tools issue no `gh`
command of their own. `tools/assess-test-weight.sh` and
`tools/assess-dependency-closure.sh` contain no `gh` invocation at all: the first
is a `find` over a checkout, the second drives Maven. There is no `gh api` call
anywhere, so there is no path by which a request method other than the ones
those four subcommands issue could be sent.

**Permissions.** The four subcommands above are reads of pull requests and of
Actions run history. On a fine-grained personal access token that corresponds to
the repository permissions "Pull requests" and "Actions" at read level, and
nothing else. Two honest caveats, because the reassuring version of this
sentence is not quite true:

- A classic personal access token has no read-only option for a private
  repository. The `repo` scope is full read and write, and `gh auth login
  --with-token` documents `repo`, `read:org` and `gist` as its minimum. If you
  are authenticated that way, the token `gh` hands these tools is far broader
  than they use. That is a property of the token, not of the tools, but it means
  "read-only credentials" is advice this repository cannot enforce for you.
- These tools use whatever credential `gh` already holds. They never read a
  token from a file or an argument, never print one, and never set one.

**They write only to temporary files, with one documented exception.** Every
tool that needs scratch space takes it from `mktemp` and removes it in an `EXIT`
trap, including on the error paths. Nothing is written into the repository being
assessed. The exception is `tools/assess-dependency-closure.sh`, which runs
`mvn validate` and `mvn dependency:tree` in your checkout. Maven resolves plugins
and artifacts into your local repository (`~/.m2/repository` by default), so that
tool does cause writes outside its temp directory. It asks Maven for nothing past
the `validate` phase and the `dependency:tree` goal, and on a plain reactor that
leaves the checkout itself untouched with no `target/` directories created. That
last part is a property of the project being measured, not a guarantee this tool
can make: `validate` still runs whatever the project binds to it. Two further
writes are opt-in and only happen if you ask for them:
`--keep-logs DIR` on that same tool, and the `GH_RUNS_CACHE_DIR` environment
variable read by `tools/lib/gh-runs.sh`.

**They send nothing anywhere.** There is no `curl`, `wget`, `nc`, `ssh`, `scp`,
`rsync`, `git push` or any other outbound client in any tool. The only network
egress is `gh` talking to GitHub, and Maven talking to your configured
repositories in the one tool that runs Maven. No telemetry, no analytics, no
usage reporting.

**`tools/assess-pr-mix.sh`'s config file is input, not code.** It used to be
loaded with `source`, which executed it as bash with your privileges. It is now
parsed as `KEY=VALUE` lines with an allowlist of three keys; a value is taken
literally, with no expansion and no escape processing, and anything that is not
a recognised assignment is a hard error. A config file is therefore data, and a
config you were handed by someone else can at worst give you wrong numbers, not
run commands. See the "Security and permissions" section of `README.md`.

## Reproducing the checks

Nothing above needs to be taken on trust. From a checkout:

```
# Every executable gh call site, statically. The anchor (start-of-line,
# whitespace, or a command-substitution/assignment/negation character) excludes
# the word "gh" in comments, error strings and Python heredocs, which a plain
# `grep -w gh` does not. Prints five call sites, all reads:
grep -nE '(^|[[:space:]]|[$()`!=(])gh (pr|run) (list|diff|view)' \
  tools/*.sh tools/lib/*.sh | grep -vE ':[[:space:]]*#' | grep -vE 'echo "|print\('
# tools/assess-pr-mix.sh:293:    if out=$(gh pr diff "$pr" --repo "$REPO" --name-only 2>"$errfile"); then
# tools/assess-pr-mix.sh:349:if ! gh pr list --repo "$REPO" --state merged --limit "$LIMIT" --search "$RANGE" \
# tools/lib/gh-runs.sh:126:    if ! rows=$(gh run list "${list_args[@]}"); then
# tools/lib/gh-runs.sh:194:    gh run view "$run_id" --repo "$repo" --json jobs --jq "$filter"
# tools/lib/gh-runs.sh:210:  if ! gh run view "$run_id" --repo "$repo" --json jobs --jq "$filter" >"$tmp"; then

# No mutating gh verb and no other network client exists (empty output is the
# passing result):
grep -nEw 'gh (api|issue|release|secret|label|gist)|curl|wget|nc|ssh|scp|rsync' \
  tools/*.sh tools/lib/*.sh

# The gh surface dynamically, offline, via the stub in tests/.
. tests/lib/gh-stub.sh
gh_stub_activate pr-mix-basic
./tools/assess-pr-mix.sh --repo owner/name --config "$GH_STUB_DIR/pr-mix.conf" \
  --since 2026-07-01 >/dev/null
grep '^gh ' "$GH_STUB_LOG"
gh_stub_deactivate
```

`tests/stubs/gh` exits 64 on any subcommand it does not recognise, and it
recognises only `pr list`, `pr diff`, `run list` and `run view`. A tool that grew
a fifth `gh` call, mutating or not, fails loudly in that harness rather than
being served a plausible answer.

To check the temp-file claim, give a run its own `TMPDIR` and count what
survives:

```
d=$(mktemp -d)
TMPDIR="$d" ./tools/assess-test-weight.sh tests/fixtures/maven/flat >/dev/null
find "$d" -mindepth 1 | wc -l   # expect 0
rm -rf "$d"
```

## Threat model

These are assessment tools for a person to run against a repository they already
have access to, from a terminal, reading the output themselves. That is the only
use they are built for, and the boundary is worth stating because the shapes
just outside it are the ones that would hurt:

- **Not a CI gate.** Nothing here is designed to be wired into a workflow that
  runs against input from a pull request. A `--repo`, a `--config` or a
  `--workflow` argument is trusted to the extent that the person typing it is.
  If you automate these tools anyway, treat every argument and the config file
  as attacker-controlled and decide for yourself whether that holds.
- **Not a sandbox.** `tools/assess-dependency-closure.sh` runs Maven in your
  checkout, which means it runs that project's build configuration, plugins and
  extensions. Running it against a repository you do not trust is running that
  repository's build, with everything that implies. This is inherent to
  measuring a Maven reactor and is not something the tool can defend against.
- **Not a secrets handler.** No tool reads, stores, prints or forwards a
  credential. `gh` owns authentication end to end.
- **The output is numbers you will act on.** The failure this repository worries
  about most is not code execution, it is a confidently formatted wrong
  percentage that retires a technique on bad evidence. Several defects of that
  shape have already been fixed in these scripts. If you find another one, that
  is an ordinary issue and a welcome one, per `CONTRIBUTING.md`.

## Supported versions

There are no releases and no version tags. `main` is the only supported state of
this repository, and a fix lands there.
