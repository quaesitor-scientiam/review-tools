# rev 182 claims

`run.vsh <base tree> <head tree>` builds `signed_other_side.c` with cc, and each V program here with
the C backend and with `-native` of both trees, and runs what was built. The recorded run was on
Ubuntu (WSL, amd64): base is vlang/v `a38dafecca`, the parent of PR 34195's merge, and head is the
merge, `29cba23bc8`. Neither commit has a `vc` snapshot of its own, so both were built with
`make local=1` from the `vc` of `0f468ecfe7`, an ancestor of both; each tree's `v version` names
its own commit. Output: `output_run.txt`. Controls: `y zero` is true and `small` is 2 in every
build; `wrap` is true on base's `-native` (64 bits) and false everywhere else.

| Claim (where) | Stands | Output line |
| --- | --- | --- |
| `x + 1 > y` with `x` u32 1 and `y` i64 -1 was true on base and in C, and is false since (SKILL.md J, corpus, reference page) | yes, on `-native` | `claim`: `1` in C, `true` on base and in the C backend of both, `false` on head's `-native` |
| A loop with that condition is skipped where it ran (SKILL.md J) | yes | `claim loop`: `3` on base, `0` on head's `-native` |
| The PR kept `x + 1` at u32 (SKILL.md J, corpus) | yes | `wrap`: `true` on base's `-native`, `false` on head's |
| In a translated file, a literal on the left of an `i32` still widens on head (SKILL.md J, the PR's exception) | yes | `i32 left`: `2147483648` on head's `-native`, `-2147483648` in its C backend |
| An operand of type `int` broke the sentence on either side (SKILL.md J) | yes | `int right` and `int left`: `2147483648` on head's `-native`, `-2147483648` in its C backend; `i32 right` is `-2147483648` in both |
