# rev 169: each claim, and the output it stands on

Outputs in this folder:

- `output_test_at_ec5638f5c9.txt`: `git show ec5638f5c9:vlib/gg/multiwindow_probe_watchdog_allocations_windows_test.c.v`
  in the vlang worktree of branch `fix-vlib-to-wide-leaks` (vlang/v#33791); ec5638f5c9 is the commit
  adversarial round 2 reviewed.
- `output_test_at_2fe3341f2e.txt`: the same file at 2fe3341f2e, the fix of the finding.
- `output_wtf8_from_wide_alloc.txt`: lines 136-138 of `vlib/builtin/utf8.c.v` at the branch head.
- `output_wtf8_to_wide_alloc.txt`: lines 86-88 of the same file.
- `output_arithmetic_106.txt`: PowerShell's `3 * 35 + 1`.
- `output_environ_from_wide_block.txt`: lines 152-175 of `vlib/os/environment.c.v` at the branch head.
- `output_round2_confirmed_finding.txt`: the confirmed finding of adversarial round 2 (workflow
  wf_891ded9c-6f2) with its three refuter votes.
- `output_sweep_windows.txt`: `sweep.vsh` run on the review machine (Windows build 26300): the test at
  ec5638f5c9 (old) and at the reworked state (new), with one extra environment entry of each length
  from 60 to 140. The script was PowerShell (`sweep.ps1`) when it made this output. It was
  converted to a V script on 2026-12-12; of the two, only the control rows (no extra variable)
  were then run side by side, at `80275ec0be`, and they printed the same lines. The 81 lengths
  were not run again. Unlike the old script, `sweep.vsh` stops when `git show` fails, when a test
  does not build, when a folder it is given is not there, and on an argument it does not know;
  and a control run that ends with an error and without `Left value` shows as `no result`, not
  as `pass`, and stops the script.
  One limit: it reads what `git show` writes to stderr only after stdout has ended, so a `git`
  that writes much to stderr would stop it for good. With a stand-in program, 60,000 characters
  on stderr came back and 1,000,000 did not.

| Claim | Where | Stands on |
| --- | --- | --- |
| The test reserved the sizes of each environment string and of its UTF-16 buffer | SKILL.md, corpus, page | output_test_at_ec5638f5c9: `take(mut taken, name)`, `take(mut taken, value)`, `take(mut taken, '${name}=${value}')`, and `take` records `s.len + 1` and `wide_size(s)` |
| `os.environ()` leaves a UTF-8 copy of every raw entry, hidden `=C:=` entries too | SKILL.md, corpus, page | output_environ_from_wide_block: `eline := unsafe { string_from_wide(p) }` for every entry of the block, before the `eq_index > 0` filter, and `eline` is not freed (by reading) |
| That copy is `3 * len + 1` bytes, `len` the entry's UTF-16 units | SKILL.md, corpus, page | output_wtf8_from_wide_alloc: `malloc_noscan(len * 3 + 1)`; output_test_at_2fe3341f2e reserves `3 * len + 1` |
| An extra entry 75 characters long failed the test with the fix in place, `[5, 0, 0, 0, 5]` | SKILL.md, corpus, page | output_sweep_windows: `old failures: 1`, `75 [5, 0, 0, 0, 5]`; `new failures: 0` |
| A comment had put extra blocks of 106 bytes (`3 * 35 + 1`) down as blocks the run makes, without finding them | SKILL.md, corpus, page | output_test_at_ec5638f5c9: `blocks of its own (106 bytes, 3 or 4 per run, were counted here)`; output_arithmetic_106: `3 * 35 + 1 = 106`; that they are os.environ copies of a 35-unit entry is not claimed |
| 1 finding, 3 of 3 refuters | corpus, page | output_round2_confirmed_finding: three votes, each `refuted=False` |
| `to_wide` of a string of `len` bytes is `(len + 1) * 2` bytes | SKILL.md, page | output_wtf8_to_wide_alloc: `malloc_noscan((value.len + 1) * 2)` (the default path of `to_wide`, utf8.c.v:23) |
