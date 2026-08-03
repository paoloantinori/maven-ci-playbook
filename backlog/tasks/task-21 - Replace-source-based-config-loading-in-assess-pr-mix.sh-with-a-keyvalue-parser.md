---
id: TASK-21
title: >-
  Replace source-based config loading in assess-pr-mix.sh with a key=value
  parser
status: Done
assignee: []
created_date: '2026-08-03 07:58'
updated_date: '2026-08-03 11:21'
labels: []
milestone: M5 - Supply chain and repo hygiene
dependencies: []
priority: high
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
assess-pr-mix.sh loads its configuration with `source "$CONFIG"`, so the config file is executed as bash with the invoking user's privileges. The header documents it as "bash-sourced" but does not warn that a config obtained from anywhere other than the user's own hands is arbitrary code execution.

Real risk today is low: the file is meant to be written by the person running the tool. It rises as soon as configs are shared, which the repository actively encourages by shipping tools/pr-mix-config.example.conf as a starting point, and it rises again if the tool is ever run in CI against a config from a pull request.

The file's actual content is three assignments of grep -E alternations. It does not need a shell interpreter.

Fix direction: parse KEY='value' lines directly, accepting only the three known keys and rejecting anything else with a clear error. That also improves diagnostics, since a typo currently produces the existing "config file must set X" message with no indication that an unrecognised key was silently ignored. Keep the file format unchanged so existing configs continue to work.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 The config file is parsed, not executed
- [x] #2 Only the three known keys are accepted, and an unrecognised key is an error rather than being silently ignored
- [x] #3 Existing config files in the documented format continue to work unchanged
- [ ] #4 A test asserts that a config containing a shell command does not execute it
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
AC 4 (a test asserting a config containing a shell command does not execute it) is deliberately NOT ticked. The implementing agent could not touch tests/, which another agent owns. The case has been routed to that agent with the exact assertions. Do not tick until it lands. DoD item 2 (/code-review) not run.
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
assess-pr-mix.sh now PARSES its config instead of executing it. Grammar: KEY=VALUE against an allowlist of the three known keys, values taken literally in single-quoted, double-quoted and bare forms with no expansion, no command substitution and no escape processing. A repeated key takes the last assignment, matching source. An unrecognised key is a hard error naming file, line number and offending line, replacing the previous silent no-op. CRLF and a missing final newline are handled.

VERIFIED INDEPENDENTLY BY THE ORCHESTRATOR. Two configs, one with a bare 'touch' on its own line and one with a command substitution inside a double-quoted value. Under HEAD's source-based loader BOTH canary files were created. Under the parser the standalone form exits 1 with 'not a KEY=VALUE assignment' and the substitution form is kept as a literal alternation branch; neither canary file is created.

Backwards compatibility proven rather than asserted: the agent extracted the parser verbatim and diffed its output against source for every config in the repo, including the example config after a concurrent agent rewrote it. All four parse to byte-identical values, and four format variants of the same patterns produce byte-identical tool output.

Two deliberate divergences from source, both improvements: KEY=$HOME is now the literal string (the entire point), and bare unquoted values containing a pipe now work, where source had actually failed on them.

The /dev/null regex pre-validation added under TASK-28 is preserved and still fires.
<!-- SECTION:FINAL_SUMMARY:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [x] #1 Run /simplify on the changed code and apply the cleanups it surfaces
- [ ] #2 Run /code-review at high effort on the final diff and resolve every finding
<!-- DOD:END -->
