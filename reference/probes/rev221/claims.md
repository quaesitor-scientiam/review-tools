# rev 221 claims

`reduce_once.c` holds the body of `field_reduce_once` as vlang commit `f85b97948d` has it (a mask
made without a barrier), a loop as the control that must show a conditional jump, and a flat
function as the control that must show none. It was compiled on macOS (arm64) by Apple clang
21.0.0 with no cross toolchain installed:

- `clang --target=i386-linux-gnu -march=i486 -O2 -ffreestanding -S -o reduce_once_i486.s reduce_once.c`
- `clang --target=x86_64-linux-gnu -O2 -ffreestanding -S -o reduce_once_x86_64.s reduce_once.c`

Both exit 0 and print nothing. The rule gives the first command without its output and file:
`clang --target=i386-linux-gnu -march=i486 -O2 -ffreestanding -S`.

| Claim (where) | Stands | Output line |
| --- | --- | --- |
| The compile for a target without conditional moves needs no cross toolchain (SKILL.md K, page) | yes | both commands ran on a Mac with Apple clang only |
| A mask written without the barrier became a jump on such a target (SKILL.md K, corpus row K) | yes | `reduce_once_i486.s`, `reduce_once`: `js .LBB0_2` |
| With conditional moves the same body has no jump (this file) | yes | `reduce_once_x86_64.s`, `reduce_once`: `cmovsl`, no `j` |
| The loop control shows a jump on both, the flat control none (this file) | yes | `control_loop`: `je`, `jne`; `control_flat`: no `j` |

The other statements of the rev (the counts of findings per round and class, what each round's
plants did) are from the result files of adversarial rounds 1 to 7 on the vlang branch
`subtle-value-barrier`, which state no value of V.
