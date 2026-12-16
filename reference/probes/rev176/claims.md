# rev 176 claims

Run on Windows with `clone_capacity.v` in this folder. Output: `output_clone_capacity.txt`, the same
for `-cc gcc`, `-cc gcc -gc none` and `-cc msvc`.

| Claim (where) | Stands | Output line |
| --- | --- | --- |
| A 64 byte array cut with `trim(32)` and cloned has `len=32 cap=64` and keeps the last 32 bytes (SKILL.md G13, changelog, corpus row) | yes | `trimmed.clone(): len=32 cap=64 secret bytes past len=32` |
| `secure_zero` stops at the length and leaves them (SKILL.md G13, page) | yes | `after secure_zero(mut wiped): len=32 cap=64 secret bytes past len=32` |
| `a[..n].clone()` copies only `n` bytes (SKILL.md G13, page) | yes | `trimmed[..32].clone(): len=32 cap=32 secret bytes past len=0` |
| `new_from_seed` and `new_from_bytes` of vlang/v commit `0a3123af0b` kept the larger capacity (corpus row) | yes | shown in that module by `test_constructors_copy_only_the_key_bytes`, which fails on the commit; not in this folder |

Control: `[]u8{len: 32}.clone()` has `cap=32` and nothing past its length.

## Blind pass

A subagent told nothing of the finding ran `/vreview` from this rev's `SKILL.md` on vlang/v
commit `0a3123af0b`, with the "Missed on" sentences of G13 left out, as they name that commit.
Its record shows no read of the fix, the corpus or the page.

| Finding | Result | Passage of its report |
| --- | --- | --- |
| `new_from_seed` copies the caller's capacity and `free` leaves the rest | caught | F1, CONFIRMED (G13), run with a trimmed 64 byte array |
| `PublicKey.new_from_bytes` copies the caller's capacity | caught | F2, CONFIRMED (G13), run the same way |
