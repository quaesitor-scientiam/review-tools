# rev 219 claims

`split_slices.v` holds the statement forms. Its C was generated with `-gc none` and each memory mode
on Windows 11 (amd64) by the compiler of vlang/v `f759dc4783`; each output holds the lines of the
three functions that take a slice, copy or free. Controls: under `-ownership`, `one_statement` has
no copy of `b` and `split` has one. A build of every output exits 0.

| Claim (where) | Stands | Output line |
| --- | --- | --- |
| `a, b := x[..n], x[n..]` gives two views under `-ownership` (SKILL.md J, page) | yes | `split_slices_ownership.txt`, `one_statement`: two `array_slice`, no clone |
| With `b := x[n..]` on its own line, `b` is a copy (SKILL.md J, page) | yes | the same file, `split`: `Array b = array__clone(...)` |
| In the default mode both forms are views (this file) | yes | `split_slices_default.txt` |
| In the reviewed code the copy was never freed (SKILL.md J, corpus) | yes, not from this probe: here `b` is freed | the refuter's run on the module: one block per signature more than base |
