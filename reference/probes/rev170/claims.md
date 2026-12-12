# rev 170: each claim, and the output it stands on

Outputs in this folder:

- `output_wsl_flags.txt`: `flags_probe.v` built in Ubuntu WSL (V 0.5.3 c5c6672, gcc), with and
  without `-d syscalls`.
- `output_windows_equiv.txt`: `equiv_probe.v` run on Windows build 26300 (V 0.5.3 728c2e0, tcc):
  the first two names `FindFirstFileW`/`FindNextFileW` give for four folders and two drive roots,
  and the inherit flag of a pipe made with `nLength` 24 and 0.

| Claim | Where | Stands on |
| --- | --- | --- |
| A `-d syscalls` build also sets `freestanding` | SKILL.md, corpus, page | output_wsl_flags.txt: `syscalls=true freestanding=true` under `-d syscalls`, `syscalls=false freestanding=false` without it |
| Windows `ls` skipping `.` and `..` has no code in the file that makes one half of the check redundant; the reason is the order the OS gives names in | SKILL.md, corpus, page | output_windows_equiv.txt: in every folder the first name is `.` and the second `..`; the drive roots give neither |
| `CreatePipe` ignores `nLength` | SKILL.md, corpus, page | output_windows_equiv.txt: `n_length=0 inherit=1 -> inherit=1`, the same as with 24; the inherit flag alone decides (`inherit=0` gives 0) |
| The rows had no code in the file to quote | SKILL.md, corpus, page | By reading `vlib/os/file.c.v` and `vlib/os/os_windows.c.v` at 7e468d4d3e: neither names `-d syscalls` implying `freestanding`, the order of `FindFirstFileW` names, or what `CreatePipe` does with `nLength` |
