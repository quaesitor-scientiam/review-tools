# rev 202 claims

Round: vlang branch `arm64-sum-match-array-len`, adversarial round 1, 2026-12-23, on
`30a5d4c8b0..89f74d7ee3` (not pushed). Run on macOS arm64 with `run.vsh`: each program is built
with `-b arm64` by the compiler of base `30a5d4c8b0`, of head `89f74d7ee3`, and, for the two
planted bugs, of head with one line changed (m4, m5 in `run.vsh`).

| Claim | Output (`runs.txt`) | Result |
| --- | --- | --- |
| a caller's const length is looked up in the sum's module | `caller_small base`, `caller_small head` | `h 1 2 3 4`, then `h 1 0 4294967297 1` |
| with the module's const larger, head prints the right values | `caller_large head` | `h 1 2 3 4` |
| the element-wise zero value writes part of an aliased element | `alias_element base`, `alias_element head` | six zeros, then `0 0 12365 12366 12367 12368` |
| a main sum's name is taken as its module | `dotless_plain`, `dotless_generic` | zeros on base; on head `0 0 6160180496 8563690784 1107296256 6772561560` and `0 0 8412786320 6167291160` |
| struct defaults are dropped in the direct variant and the alias element | `defaults head` | `item 0`, `alias 0`; base prints `item 0` and exits 11 |
| `b.cur_module` in place of `module_name` passes the three new tests | the three `m4 test` rows, `own_const m4` | exit 0 each; `zero ints 0 6772560552` against `zero ints 0 0` |
| `return none` passes the three new tests | the three `m5 test` rows, `plain_field m5` | exit 0 each; `0 0` against `5 5` |
| the older test fails for that bug only with `-b arm64` | the two `native_fixed_array_field_defaults_test.v` rows | exit 0 by default, exit 1 with `-b arm64` |

The numbers in `alias_element head`, `dotless_plain head`, `dotless_generic head` and
`own_const m4` that the program never wrote are leftovers in memory. In the three recorded runs
of this review one number in each `dotless` row changed, and the numbers of `alias_element head`
and `own_const m4` stayed the same.

Not part of `run.vsh`: that no CI step passes `-b arm64` to that test. In the vlang tree,
`git grep -nE -- '-b[ =]+arm64' 89f74d7ee3 -- .github ci` prints no line.
