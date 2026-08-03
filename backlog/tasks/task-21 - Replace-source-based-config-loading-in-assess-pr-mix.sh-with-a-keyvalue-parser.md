---
id: TASK-21
title: >-
  Replace source-based config loading in assess-pr-mix.sh with a key=value
  parser
status: To Do
assignee: []
created_date: '2026-08-03 07:58'
updated_date: '2026-08-03 08:12'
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
- [ ] #1 The config file is parsed, not executed
- [ ] #2 Only the three known keys are accepted, and an unrecognised key is an error rather than being silently ignored
- [ ] #3 Existing config files in the documented format continue to work unchanged
- [ ] #4 A test asserts that a config containing a shell command does not execute it
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [ ] #1 Run /simplify on the changed code and apply the cleanups it surfaces
- [ ] #2 Run /code-review at high effort on the final diff and resolve every finding
<!-- DOD:END -->
