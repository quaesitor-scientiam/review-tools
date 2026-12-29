# rev 214 claims

`count_wrap_probe.v` is built against a vlang-science/vsl tree with gcc and the cuda flag and run
once. `output_windows.txt` holds its run in two trees: the commit the adversarial round reviewed
(`775df270`) and the fix (`727827c7`), on Windows 11 (amd64) with V 0.5.3 `74cec6a`, gcc 16.2,
CUDA 12.9 and a GTX 1080 Ti. Controls: a count of 3 gives 24 bytes in both trees; a count of -1 is
an error in both.

| Claim (where) | Stands | Output line |
| --- | --- | --- |
| A count just past two to the power 61 of eight-byte elements came back as success with eight bytes (SKILL.md G3, corpus, changelog) | yes | `reviewed_775df270 wrap new OK size=8 ptr_nil=false` |
| The fix refuses that count (not stated in the rule; the control for the row above) | yes | `fix_727827c7 wrap new ERR` |
| The generated planted bugs hold none for the one-line release method (SKILL.md J) | yes | `output_vprobe_list.txt`: rows for `destroy`, none for `free` |

Not shown by this probe, taken from the round's own runs and reading: the release method with an
empty body passes all seven tests (run in the vsl session, `adv_rows.ps1` row `empty_free`, exit 0);
six of seven tests return early without the variable, and one CI step sets it for one other file
(three refuters, by reading `ci.yml`, `bin/test` and `bin/test-windows`); the header requires a
pointer from its own allocator and promises an error only for a second release (three refuters,
`cuda_runtime_api.h` of CUDA 12.9, lines 5612 to 5626); the only include lines are in the Windows
flags file (three refuters, by search).

`output_vprobe_list.txt` is `vprobe mutate --list` on `cuda/gpu/memory.v` of `775df270` against the file at the
merge base; the paths in it are those of the scratch copies it read.
