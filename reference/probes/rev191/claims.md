# rev 191 claims

`run.vsh <base tree> <head tree>` builds each program here with base and with head on the C backend
and runs it. `mutants.vsh <head tree>` runs the change's test on copies of head with other
conditions and shows the field's type on targets the test does not list. Base is vlang/v
`2ec7552397`, head `6647b7b68f`, both with the compiler built from `2ec7552397` (the commit changes
`vlib` only), on macOS arm64. Outputs: `output_run.txt`, `output_mutants.txt`. Controls:
`ctl_pass` prints `int 5` on both and `ctl_fail` fails on both; the unchanged condition passes the
test and `i386` alone fails it.

| Claim (where) | Stands | Output line |
| --- | --- | --- |
| Passed into `type Sm = int \| string` the value is not matched and only `end` is printed (corpus) | yes | `sum_arg`: base `int 5 \| end`, head `end` |
| Returned or appended it gives a C error (corpus) | yes | `sum_ret`, `sum_append` |
| `Sm(x)` is refused (corpus, SKILL.md K says one context loses the value and another fails) | yes | `sum_cast`: cannot cast `i64` to `Sm` |
| `is int`, the `match`, `$if T is int`, `$if f.typ is int` and the `u32` sum go the other way, with no diagnostic (corpus) | yes | `dispatch`: base `true \| match int \| T int \| field int \| field int \| u32` |
| `x := [ts.tv_sec]` and `.map` are `[]i64` and refused; the literal in the call builds (corpus, SKILL.md K) | yes | `arr_var`, `mapa` fail on head; `arr` ok on head |
| `i386 \|\| arm32` and `x32 && linux` pass the change's test (corpus) | yes | `output_mutants.txt`: test exit 0 for both |
| Those two are wrong on targets the test omits | yes | `i386 \|\| arm32`: `i64` on rv32, wasm32, ppc; `x32 && linux`: `i64` on freebsd and macos i386 |
| The inline passes' notes name `int`, `i32` and `&int`, and no container (corpus); that their table had no sum type is from the report of the round | yes | read in that branch's review notes, which are not in this repository |
