# rev 179 claims

`run.vsh <base tree> <head tree>` runs each program here with the old import and, on head, with the
new one. The recorded run was in Ubuntu WSL on vlang/v `ea73235600` (base) and on commit
`f4f35a9002` on top of it (head). Output: `output_run.txt`. Controls: `plain` passes in all three,
`interface_return` fails only with the old import on head.

The scripts were shell scripts when they made these outputs, and were converted to V scripts on
2026-12-17. `run.vsh` and the old `run.sh`, run in Ubuntu WSL on the same two commits, both printed
the 72 recorded lines. The old one took the trees from `BASE` and `HEAD`. `designs/mk.sh`, `mk2.sh`
and `mk3.sh` held the programs in their own text: these are now the three lists, and `mk.vsh`
writes the same 89, 61 and 16 files, byte for byte. It takes the folder as an argument and does not
empty one that is there.

| Claim (where) | Stands | Output line |
| --- | --- | --- |
| An embedded key type or `Derivator` loses its promoted methods (SKILL.md K, corpus, changelog) | yes | `embed_key`, `embed_interface`: `unknown method or field` with the old import on head |
| A struct that embeds `Derivator` is no longer taken as one (SKILL.md K) | yes | `embed_as_interface`: `doesn't implement method` |
| A sum type variant, an interface's return type and a `[]thread` break (SKILL.md K, corpus, changelog) | yes | `sum_type`, `interface_return`, `thread_array` |
| A chained call on a user's alias breaks and a lone call does not (SKILL.md K, corpus) | yes | `alias_chain` fails, `alias_split` is ok |
| A cast to an alias of a pointer warns (corpus) | yes | `pointer_alias`: `ok, warning: casting` |
| A method as a value, and `T.m` called with `mut`, break with either import (corpus) | yes | `method_value`, `method_expr_mut` |
| A write to the key in `derive_shared_secret` failed only the old path's test, one in HPKE none (SKILL.md J, corpus, changelog) | yes | run in the reviewed tree, not in this folder; after the fix `test_private_key_methods_keep_the_keys` and `test_kem_keeps_the_callers_secret_key` fail on them |
| `implements` and `match` on the interface break (SKILL.md K) | yes | `implements`: `is not an interface type`; `match_interface`: `cannot match alias type` |
| A static method on the user's alias breaks (SKILL.md K) | yes | `alias_static`: `must be initialized` |
| A comptime type check takes the other branch, only with `import ... as` (SKILL.md K) | yes | `comptime_field`: `false` with the old import on head; the same program without `as m` printed `true` |
| The printed form of `SharedOpts` changes (SKILL.md K) | yes | `printed_options`: `false` with the old import on head |
| Of 152 programs that base runs, 46 change with aliases and 1 with the old types kept (SKILL.md K) | yes | `output_designs.txt`; the programs come from `designs/programs1.txt` to `programs3.txt`, which `designs/mk.vsh` writes out, and this folder |
| A bit the function masks hides a write from a vector test (SKILL.md J) | yes | first blind pass: byte 1 in `x25519_dh` failed `test_official_vectors`; round 2 and the second pass: a masked bit of byte 0 failed no test |

## Blind passes

Each pass was one subagent that was told nothing of the findings, with this rev's `SKILL.md` minus
the "Missed on" passages of its two bullets, which name the findings. An earlier run with the first draft of the Angle K bullet missed the
embedded interface and the printed names (SKILL.md K says so); the bullet was reworked, and the two
passes below came after that. Pass 1 used that rework; pass 2
the text of this rev, except the note on `import m as x`, added afterwards from its report.

| Confirmed finding | Pass 1 | Pass 2 |
| --- | --- | --- |
| Round 1: interface method that returns a key type | caught | caught |
| Round 1: method expression called with `mut` | caught | caught |
| Round 1: method as a value | caught | caught |
| Round 1: `[]thread` filled from a method | caught | caught |
| Round 1: printed form of `SharedOpts` and its defaults | in part: names of the key types, not `SharedOpts` | caught, without the broken indentation |
| Round 1: README says exactly two uses break | caught | caught |
| Round 2: no test that the callers' keys stay unchanged | in part: `derive_shared_secret`, but HPKE reported as covered | caught, HPKE included |
| Round 2: struct that embeds `Derivator` | caught | caught |
| Round 2: chained call on a user's alias | caught | caught |
