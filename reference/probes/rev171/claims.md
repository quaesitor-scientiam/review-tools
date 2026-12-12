# rev 171: each claim, and the output it stands on

Outputs in this folder (Windows build 26300, `output_v_version_windows.txt`; WSL `V 0.5.3 c5c6672`):

- `output_source_lines.txt`: the `$if` lines 112 and 127 of `vlib/os/file.c.v` in the vlang/v
  worktree of branch `os-survivor-tests`, and the exit line of `cmd_mutate` in `probes/vprobe.v` on
  this branch.
- `output_compile_drops_windows.txt`: `compile_drops.vsh` on Windows. Each row plants one clause drop
  in a copy (`file.c.v` in a copy of `vlib/os`, checked with `v -shared -check`; `vprobe.v` alone,
  with `v -check`). Rows "old" are the drops before rev 171, rows "new" the drops after; the
  control row (no change) is OK.
- `output_test_before_fix_windows.txt`: `vprobe_mutants_test.v` of this branch run against
  `origin/main`'s `probes/vprobe.v`.
- `output_breaks_windows.txt`: `breaks.vsh`, the test run once per deliberate break of the fix,
  with the assertion that fails.
- `output_tests_windows.txt`, `output_tests_wsl.txt`: `v test probes` on each, and in WSL
  `tests/vprobe/run.vsh`.
- `output_maploop_windows.txt`: `maploop_probe.vsh`, a `vprobe mutate` run on a map loop and an
  array loop.
- `output_survivors_windows.txt`: `survivor_probe.vsh`, what `clause_drops` and `top_clause_drops`
  give on 20 lines, unmutated and under each mutant that survived the mutation run of this rev.
- `output_mutate_windows.txt`: the `vprobe mutate` run of `top_clause_drops` (34 mutants), with
  its dispositions in `dispositions.tsv`.

The four scripts were PowerShell (`.ps1`) when they made these outputs, and the outputs still
name them so. They were converted to V scripts on 2026-12-12. Each old script and its conversion
were then run on the same inputs on Windows: `breaks`, `compile_drops` and `survivor_probe`
printed the same lines, and `maploop_probe` the same text once the line breaks PowerShell adds to
long lines were taken out. The line numbers in `survivor_probe.vsh` are those of the branch state
it first ran on, which no commit holds; in `probes/vprobe.v` of commit `d8e8310` the same five
lines stand two lower, and the comparison ran on that file with the numbers moved by two.
One row differs in layout: when a break fails with no assertion line, `breaks.vsh` prints the last
three lines of the test output on one line, where the old script left their line ends in.
Where an old script showed a PowerShell error (a compiler that cannot be started, a file shorter
than a row's line number, an option with no value, an input file that is not there), the new one
prints the reason itself. The new scripts also end with exit 2 on an argument they do not know and
on an option name that is shortened; `breaks.ps1`, the one old script this was run on, took the
shortened `-Prob` and passed over an argument it did not know.

| Claim | Where | Stands on |
| --- | --- | --- |
| The drop of the first clause of `$if freestanding \|\| syscalls {` left `syscalls {`, which does not compile | SKILL.md, corpus, page | output_test_before_fix: `['$if a \|\| ', ' \|\| b']` (the keyword is in the drop); output_compile_drops: `file.c.v:112 old first: 112:2: error: unexpected name` with `[line 112: syscalls {]` |
| Kept as `$if syscalls {` and `$if freestanding {` they compile | SKILL.md, page | output_compile_drops: `file.c.v:112 new first: OK`, `file.c.v:112 second: OK` |
| The same for `$if !freestanding && !syscalls {` | page | output_compile_drops: `127 old first: ... undefined ident`, `127 new first: OK` |
| Three rows on `vlib/os/file.c.v` were INVALID and gave real results when planted by hand | SKILL.md, corpus, page | Reported by the session that ran `vprobe mutate` on `os-survivor-tests` (rows 14, 30, 32); not rerun here. The compile rows above are the mechanism. |
| `return if survived > 0 \|\| ...` lost `if ` with its first clause and both branches with its last | corpus, page | output_compile_drops: `exit old first: ... unexpected keyword else`, `exit old last: ... expecting }`; `exit new first: OK`, `exit new last: OK` |
| A loop cut over a map shows as NOT APPLICABLE, not INVALID | SKILL.md, page | output_maploop: `maploop_probe.vsh` runs `vprobe mutate` on a map loop and an array loop. The map loop's three cuts fail to build ("does not support indexing", "unknown function: m.reverse") and are reported `NOT APPLICABLE (the iterable cannot be sliced: a map or an iterator)`; the array loop's cuts run (two KILLED by test_total_arr). |
| `vprobe` keeps the keyword after `$if`, `} $else $if`, `return if` and an assignment of `$if` | SKILL.md, corpus, page | output_breaks: each break of one of these fails its own assertion; output_tests_windows / output_tests_wsl: all pass with the fix |
