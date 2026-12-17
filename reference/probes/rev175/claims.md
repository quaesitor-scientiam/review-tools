# rev 175 claims

Run on macOS (arm64, Apple clang 21) with `run.vsh <base compiler> <compiler of the change>`. Base
is vlang master at `22e34b7e7f`; the change is the uncommitted one the adversarial round reviewed,
over the same commit. Each row puts the shift between an `add` on a 16-bit named operand and an
`adc`, so the checker refuses the program when it takes the count for one that masks to 0. The
first two rows are the controls. Output: `output_shifts.txt`.

The script was a shell script (`run.sh`) when it made this output. It was converted to a V script
on 2026-12-17. The compilers of that day were not at hand: both scripts were run on macOS with
vlang/v `c1ea4a66c1` as base and `5d85d96925`, changed in how it reads a suffix, as the change, and
printed the same 13 lines. The V script stops with exit 2 when a compiler, `clang` or `timeout` is
missing; the old one printed `rejected ()`.

| Claim (where) | Stands | Output line |
| --- | --- | --- |
| The assembler refuses a shift of a symbol with no size, for `shl` (SKILL.md, corpus row, changelog) | yes | `amd64: shl rsym, 32` and `i386: shl rsym, 32`: `ambiguous operand size` |
| The checker refused `shld rsymb, rax, 32` on amd64, which clang assembles (SKILL.md, corpus row) | yes | `amd64: shld rsymb, rax, 32`: rejected by both, `clang: assembles`; `xsym` in its place is accepted |
| It misread the count of `shld rsym, eax, 32` on i386 (SKILL.md, corpus row) | yes | `i386: shld rsym, eax, 32`: accepted by both; `ebx` and `xsym` in its place are rejected |
| Base and the reviewed change give the same answers (the finding is no regression) | yes | every row |
