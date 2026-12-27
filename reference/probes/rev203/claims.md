# rev 203 claims

Run on Windows with V 0.5.3 017fab1: `v run slices.v` gave `out_run.txt`, and `v -o slices.c
slices.v` the C whose lines on the slices are in `out_c.txt`. The last line of `out_c.txt` is a
count made over the whole C file.

| Claim | Where | Output |
| --- | --- | --- |
| a slice of a fixed array is a new heap array, inside `unsafe {}` too | G15, page | `fixed unsafe 1`, `fixed head 1`, `fixed tail 3` (a write to the slice does not reach the array); `new_array_from_c_array` for `c`, `d` and `e` |
| the same for a slice passed as a plain argument | G15 (no exception named) | `fixed plain argument is a view: false`; `heap plain argument is a view: true` is the control |
| the same for a field, in a method | G15 | `new_array_from_c_array` in `Holder__whole` |
| a slice of a heap array in `unsafe` is a view | G15 | `heap unsafe 55`; `heap clone 1` is the control |
| a slice written as a `mut` argument is a view | G15, page | `fixed mut argument 55`, `fixed mut tail argument 55`, `fixed mut field argument 55` |
| the generated C holds only the functions the program reaches | G15, page | `Holder__whole` is there; `lines that hold never_called: 0` |

Not run here: `memdup` of a local whose field address is taken is the claim of rev 200, moved to
another line. What `Scalar.bytes` and `Scalar.equal` do was read in the C that `9861ea2558`
generates for `scalar_test.v`: one and two calls of `new_array_from_c_array`.
