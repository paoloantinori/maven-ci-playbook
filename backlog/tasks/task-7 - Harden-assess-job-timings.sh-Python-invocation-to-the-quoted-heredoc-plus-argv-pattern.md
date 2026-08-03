---
id: TASK-7
title: >-
  Harden assess-job-timings.sh Python invocation to the quoted-heredoc plus argv
  pattern
milestone: M1 - Trustworthy measurements
status: To Do
assignee: []
created_date: '2026-08-03 07:58'
labels: []
dependencies: []
priority: low
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
assess-job-timings.sh passes its Python programs to `python3 -c "..."` inside a DOUBLE-quoted bash string, which means bash expands the program text before Python sees it. The multi-run mode interpolates the temp file path directly into Python source as `open('$tmpfile')`, and both modes need `\"` escaping throughout the f-strings to survive bash.

assess-experiment-accuracy.sh already does this correctly: `python3 - "$tmpfile" "$CONTROL_PATTERN" ... <<'PY'` with a quoted heredoc, so the program text is opaque to bash and the values arrive through sys.argv. Its own comment explains why.

mktemp output is safe in practice, so this is not an exploitable defect today; it is a robustness and consistency issue. The current form breaks the moment any shell variable containing a quote, backslash, or dollar sign is interpolated, and it makes the embedded Python harder to read and lint.

Fix direction: convert both modes of assess-job-timings.sh to the quoted-heredoc plus argv pattern already established in assess-experiment-accuracy.sh, and drop the now-unnecessary backslash escaping in the f-strings.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Both single-run and multi-run modes use a quoted heredoc so bash performs no expansion on the Python source
- [ ] #2 All values reach Python through sys.argv rather than string interpolation
- [ ] #3 Output is byte-identical to the current implementation for the same input
- [ ] #4 The escaping workarounds in the f-strings are removed
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [ ] #1 Run /simplify on the changed code and apply the cleanups it surfaces
- [ ] #2 Run /code-review at high effort on the final diff and resolve every finding
<!-- DOD:END -->
