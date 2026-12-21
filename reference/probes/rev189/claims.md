# rev 189 claims

Round: vlang/v branch `claude/project-thread-iuvp05`, adversarial round 1, 2026-12-20, on commit
`2e91b86e49` (base `d851e2ad81`). Run on Linux x86-64 with `run.vsh`, default C compiler.

| Claim | Output | Result |
| --- | --- | --- |
| with a cached hash the second MAC is wrong, base is right | outputs/programs.txt, `kept_array.v` | reviewed `true` then `false`, base `true` twice |
| with one kept array the MAC is all zeros | same, `constant hash` | reviewed zeros, base the array |
| `free` on the zero value crashes, base accepts it | same, `zero_value.v` | reviewed `invalid memory access`, base `no crash` |
| a block size below the hash's own leaves the padded key | same, `padded_key_left.c.v` | `sha256 32: 1`, control `sha256 64: 0` |
| the four new tests fail with `-autofree` | outputs/tests.txt, first block | 4 failed |
| `if d.nx > 0` and the wipe behind the release pass the digest's test file, and the HMAC test catches both | their blocks | alone 1 passed, all tests 1 failed |
| the wipe behind `$if prealloc { return }` passes every test | its block | 6 passed |
| `a.data != b.data` for `any_overlap` passes every test and wipes the caller's key | its block | 6 passed, `key unchanged false` |
| `d.x = x[..]` shares memory in one mode and clones in another | outputs/programs.txt, `slice_field.v` | `true` by default and with `-gc none`, `false` with `-autofree` |

Not run here: that a hash clones its input with `-autofree` was read in the generated C.
`-ownership` was run by the round only.

Blind pass (one subagent, 256,326 tokens, 2026-12-20) on `2e91b86e49`, with a copy of the skill
without this rev's "Missed on" passages. It reported the first seven corpus rows of this rev. It
listed the two bugs of the last row as caught by the tests, which a rerun confirmed. After it, the
point *State* (a buffer whose fill count is 0) was taken out of the Angle J bullet, the point
*Whole suite* was added, and the last row was rewritten, so those have had no blind pass.
