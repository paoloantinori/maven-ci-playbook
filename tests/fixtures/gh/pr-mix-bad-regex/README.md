# Scenario: pr-mix-bad-regex

`pr-mix.conf` carries one unbalanced parenthesis in `JAVA_PATTERNS`. Everything
else about the scenario is deliberately healthy: one PR, listed successfully,
whose diff touches `app/src/main/java/com/example/App.java` and which any working
configuration would classify as `HUB_AFFECTED`.

The classification loop reads each pattern as
`grep -qE ... && echo true || echo false`, and that idiom folds grep's exit 2
(invalid regex) into `false`, identically to a genuine non-match. So one typo in
a config file sent EVERY PR to `NO_UNIT` and printed the disqualifying verdict
from `playbook/01-assess-first.md`'s decision table with nothing dropped, so not
even the drop-rate warning fired.

Against the pre-fix implementation (`git archive 0c7231c^ tools`):

```
#301    NO_UNIT         Java change in the hub module
PRs listed:         1
PRs classified:     1
Triggers unit tests: 0 (0%)
Beneficiary share of classified: 0% -- this is the ceiling for
rc=0
```

grep's own complaint does reach stderr, twice, but the assessment skill drives
this tool with its output redirected into a report, which is where those two
lines go missing and the 0% does not.

## Expected

```
tools/assess-pr-mix.sh --repo owner/name --config "$GH_STUB_DIR/pr-mix.conf" --since 2026-07-01
```

Exit status 1, before any `gh` call, with nothing on stdout and this on stderr:

```
Error: JAVA_PATTERNS is not a valid 'grep -E' pattern, so every PR would be
misclassified rather than matched. grep reported: grep: Unmatched ( or \(
  JAVA_PATTERNS=app/(|core/|serdes/
```

The single PR and its diff exist so that a regression which moved the validation
after the fetch would still produce a classifiable sample, and the case would
then fail on the 0% rather than pass on an empty one.
