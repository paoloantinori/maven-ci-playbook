# Scenario: pr-mix-list-failure

`gh pr list` itself fails. There is no `pr-list.json`, only a `pr-list.err`, so
the stub replays that on stderr and exits 1 the way the real CLI does for a repo
that cannot be resolved, an expired token, or a search qualifier GitHub rejects.

This is `pr-mix-all-dropped`'s failure one level further out, and it used to be
the more dangerous of the two. The listing was consumed through a process
substitution (`done < <(gh pr list ...)`), which discards the command's exit
status, so every one of those failures arrived at the summary as zero listed PRs
and printed `No PRs found in range.` at exit 0. That is byte-identical to the
genuine empty-window answer in `pr-mix-empty`.

Against the pre-fix implementation (`git archive 0c7231c^ tools`):

```
PRs listed:         0
PRs classified:     0
No PRs found in range.
rc=0
```

## Expected

```
tools/assess-pr-mix.sh --repo owner/name --config "$GH_STUB_DIR/pr-mix.conf" --since 2026-07-01
```

Exit status 1. The banner line is printed on stdout, then on stderr:

```
Error: gh pr list failed, so no sample was collected. This is a
data-collection failure, not a finding about owner/name. gh reported:
  GraphQL: Could not resolve to a Repository with the name 'owner/name'. (repository)
```

No table, no summary, and above all no `No PRs found in range.`: the point of the
scenario is that a collection failure and an empty window must not render the
same.

The config is a copy of `pr-mix-basic`'s. It is never reached in a passing run,
and it is present so that a regression that moved the listing before the config
checks would still be exercising a valid config rather than failing for an
unrelated reason.
