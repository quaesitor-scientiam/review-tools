# rev 171: each claim, and the output it stands on

Outputs in this folder (Windows build 26300, `output_v_version_windows.txt`; WSL `V 0.5.3 c5c6672`):

- `output_source_lines.txt`: the `$if` lines 112 and 127 of `vlib/os/file.c.v` in the vlang/v
  worktree of branch `os-survivor-tests`, and the exit line of `cmd_mutate` in `probes/vprobe.v` on
  this branch.
- `output_compile_drops_windows.txt`: `compile_drops.ps1` on Windows. Each row plants one clause drop
  in a copy (`file.c.v` in a copy of `vlib/os`, checked with `v -shared -check`; `vprobe.v` alone,
  with `v -check`). Rows "old" are the drops before rev 171, rows "new" the drops after; the
  control row (no change) is OK.
- `output_test_before_fix_windows.txt`: `vprobe_mutants_test.v` of this branch run against
  `origin/main`'s `probes/vprobe.v`.
- `output_breaks_windows.txt`: `breaks.ps1`, the test run once per deliberate break of the fix,
  with the assertion that fails.
- `output_tests_windows.txt`, `output_tests_wsl.txt`: `v test probes` on each, and in WSL
  `tests/vprobe/run.vsh`.
- `output_maploop_windows.txt`: `maploop_probe.ps1`, a `vprobe mutate` run on a map loop and an
  array loop.
- `output_survivors_windows.txt`: `survivor_probe.ps1`, what `clause_drops` and `top_clause_drops`
  give on 20 lines, unmutated and under each mutant that survived the mutation run of this rev.
- `output_mutate_windows.txt`: the `vprobe mutate` run of `top_clause_drops` (34 mutants), with
  its dispositions in `dispositions.tsv`.

| Claim | Where | Stands on |
| --- | --- | --- |
| The drop of the first clause of `$if freestanding \|\| syscalls {` left `syscalls {`, which does not compile | SKILL.md, corpus, page | output_test_before_fix: `['$if a \|\| ', ' \|\| b']` (the keyword is in the drop); output_compile_drops: `file.c.v:112 old first: 112:2: error: unexpected name` with `[line 112: syscalls {]` |
| Kept as `$if syscalls {` and `$if freestanding {` they compile | SKILL.md, page | output_compile_drops: `file.c.v:112 new first: OK`, `file.c.v:112 second: OK` |
| The same for `$if !freestanding && !syscalls {` | page | output_compile_drops: `127 old first: ... undefined ident`, `127 new first: OK` |
| Three rows on `vlib/os/file.c.v` were INVALID and gave real results when planted by hand | SKILL.md, corpus, page | Reported by the session that ran `vprobe mutate` on `os-survivor-tests` (rows 14, 30, 32); not rerun here. The compile rows above are the mechanism. |
| `return if survived > 0 \|\| ...` lost `if ` with its first clause and both branches with its last | corpus, page | output_compile_drops: `exit old first: ... unexpected keyword else`, `exit old last: ... expecting }`; `exit new first: OK`, `exit new last: OK` |
| A loop cut over a map shows as NOT APPLICABLE, not INVALID | SKILL.md, page | output_maploop: `maploop_probe.ps1` runs `vprobe mutate` on a map loop and an array loop. The map loop's three cuts fail to build ("does not support indexing", "unknown function: m.reverse") and are reported `NOT APPLICABLE (the iterable cannot be sliced: a map or an iterator)`; the array loop's cuts run (two KILLED by test_total_arr). |
| `vprobe` keeps the keyword after `$if`, `} $else $if`, `return if` and an assignment of `$if` | SKILL.md, corpus, page | output_breaks: each break of one of these fails its own assertion; output_tests_windows / output_tests_wsl: all pass with the fix |
