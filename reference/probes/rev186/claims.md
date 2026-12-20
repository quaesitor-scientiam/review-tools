# rev 186 claims

`run.vsh <base tree> <head tree>` builds `translated_constants.c` with cc, and each V program here
with the C backend and with `-native` of both trees, and runs what was built. The recorded run was
on Ubuntu (WSL, amd64): base is vlang/v `53079381`, and head is the same commit with
`reviewed_head.patch` applied, the version the adversarial round reviewed. Both trees therefore
print the same commit, and the labels `base` and `head` tell them apart. Output: `output_run.txt`.
Controls: `plain` is false in every build; `named` is 720 in the C backend and on base's
`-native`, and 208 on head's.

| Claim (where) | Stands | Output line |
| --- | --- | --- |
| In a translated file, `u > -two` with `u` u32 1 was false on base and in C, and true on head (SKILL.md J, corpus) | yes | `negated`: `false` with cc and on base's `-native`, `true` on head's |
| The same for `u > (-two >> 1)` (corpus) | yes | `shifted`: `false`, `false`, `true` |
| In a translated file, `b + two` with `b` u8 255 was 257 and became 1 (corpus) | yes | `narrow sum`: `257` with cc and on base's `-native`, `1` on head's |
| In a normal file, `b + large` with `b` u8 120 and `large` 600 was 720 and became 208 (SKILL.md J, corpus) | yes | `named`: `720` on base's `-native`, `208` on head's |
| An enum stored as `u32` above the signed range compared as a negative value on head (corpus) | yes | `enum`: `false` on base's `-native`, `true` on head's |
| V's C backend is itself wrong on a rune sum in a translated file, so it cannot be the reference there (SKILL.md J) | yes | `rune sum`: `false` with cc, `true` in the C backend of both |
| A decimal literal with underscores stayed wrong on head (corpus) | yes | `spaced`: `true` in the C backend, `false` on head's `-native` |
| In a normal file, `i64(-1) < u - c` with `u` u32 1 and an untyped constant `c` of 5 was wrong on base and stayed wrong on head (SKILL.md J) | yes | `difference`: `true` in the C backend, `false` on both trees' `-native` |
| `u < sizeof(u8) - 2` with `u` at the top of u32 was right on base and wrong on head (SKILL.md J) | yes | `size`: `true` in the C backend and on base's `-native`, `false` on head's |

## The later round

`run.vsh <base tree> <head tree> later` does the same for `later_translated.c`, `later_translated.v`
and `later_normal.v`. Base is vlang/v `c5e72cd7`, and head is that commit with `later_head.patch`
applied, the version the round of 2026-12-19 reviewed. Output: `output_later.txt`. Controls:
`plain` is true and `short sum` false in every build; `size above` is true only on head's
`-native`.

| Claim (where) | Stands | Output line |
| --- | --- | --- |
| `l < sizeof(u8) - 2` with `l` i64 4294967296 was false on base and in C, and true on head (SKILL.md J, corpus) | yes | `size above`: `false` in the C backend and on base's `-native`, `true` on head's |
| In a translated file, a sum of 70 terms after `u` beside `i` i32 -1 turned from false to true (SKILL.md J, corpus) | yes | `long sum`: `false` with cc and on base's `-native`, `true` on head's |
| An enum stored as u32 was corrected under a cast and not under `==` (SKILL.md J, corpus) | yes | `enum cast`: `18446744073709551615` on base's `-native`, `4294967295` on head's; `enum equal`: `true` in the C backend, `false` on both trees' `-native` |
| `u + n > h` with `u` u32 1, `n` int -3 and `h` u64 4294967296 was right on base and wrong on head (SKILL.md J, corpus) | yes | `mixed sum`: `true` in the C backend and on base's `-native`, `false` on head's |
| The first fix counted constants only, and a chain of 64 constants was still compared wrongly; moving the limit moved the wrong answer (SKILL.md J) | yes | `output_chain.txt`: `t64` is wrong in the first fix, `n64` in the second, none without a limit |
