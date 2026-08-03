# Scenario: pr-mix-empty

`gh pr list` returns `[]`. Nothing failed, the window simply held no merged PRs.

## Expected

```
tools/assess-pr-mix.sh --repo owner/name --config "$GH_STUB_DIR/pr-mix.conf" --since 2026-07-01
```

Exit status 0, PRs listed 0, PRs classified 0, and the closing line
`No PRs found in range.`

Note what this output is NOT: it must stay distinct from `pr-mix-all-dropped`,
where the same "0 classified" arises because every diff failed. Reading a
collection failure as an empty window is the mistake this pair of scenarios
pins down.

A test that puts the stub on PATH incorrectly lands here too: the real `gh pr
list --search` against a nonexistent repo also answers with an empty list and
exit 0. `gh_stub_activate` in `tests/lib/gh-stub.sh` checks that `gh` resolves
to the stub for exactly that reason.
