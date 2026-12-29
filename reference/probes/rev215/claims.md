# rev 215 claims

`empty_struct_size_probe.v` imports nothing and is built once per C compiler with the fallback
off. `output_sizeof_windows.txt` holds its four runs on Windows 11 (amd64) with V 0.5.3 `74cec6a`:
gcc 16.2, clang, the bundled tcc and MSVC. Control: `sizeof(f64)` is 8 under all four.

`output_vprobe_list.txt` is `vprobe mutate --list` on `cuda/gpu/memory.v` of vsl commit `727827c7`
against the file at the merge base; the paths in it are those of the scratch copies it read.

`output_planted_rows_windows.txt` holds the hand-planted versions of the count check, run in the
vsl session against the test file before and after the fix (`0732dec0`), and the test file per
compiler; gcc, CUDA 12.9, a GTX 1080 Ti. Controls: the unchanged code passes, a check that never
fires fails.

| Claim (where) | Stands | Output line |
| --- | --- | --- |
| gcc and clang give a struct without fields no byte, tcc and MSVC one (SKILL.md J, corpus, changelog) | yes | `output_sizeof_windows.txt`: `direct=0` for gcc and clang, `direct=1` for tcc and msvc |
| tcc stops on that module's headers on Windows (SKILL.md J) | yes | `output_planted_rows_windows.txt`: `tcc: exit=1 ... host_defines.h:167` |
| With no compiler named V takes tcc first and another compiler only when tcc fails (SKILL.md J) | yes | the same file: `default_cc: ... implicit tcc could not be used ... regenerating it with gcc.exe` |
| The generated list holds `count <= 0` and `elem >= 0` and nothing for the third comparison (SKILL.md J, corpus) | yes | `output_vprobe_list.txt`: rows 6 and 7; no row plants `i64(count) >=` |
| With the neighbour operator and with the limit at two to the power 50 every test passed (SKILL.md J, corpus, changelog) | yes | `output_planted_rows_windows.txt`: `ge: exit=0`, `limit_2_50: exit=0` in the first block |
| MSVC builds the file and fails the assert with 3 against 0 (SKILL.md J) | yes | the same file: `reviewed_727827c7 msvc: ... Left 3, Right 0`; the fix passes: `fix_0732dec0 msvc: exit=0` |
| With the element size in the division replaced by 8 every test passed (SKILL.md J) | yes | the same file: `div_by_8: exit=0` |
| A test on the last accepted value fails both (the control for the row above) | yes | the second block: `ge: exit=1`, `limit_2_50: exit=1` at the new test |

Not shown by these files, by reading in the round (three refuters each, and the session's own read
of the lines): the job starts on a manual dispatch only (`ci.yml` line 501 of `727827c7`) and
leaves with exit 0 before the test line when no GPU is visible (lines 557 to 559); the workflow's
input text says the GPU runner is not configured (line 19); `bin/test` hides every test under
`cuda` without its CUDA option and `bin/test-windows` excludes the folder. Not run anywhere: the
test file under tcc on Linux, where the module includes no CUDA header.
