# rev 174 claims

Run on macOS (Apple silicon) on 2026-12-15 against vlang branch `claude/fastc-block-locals`
at `233101293b`, base `96111efb13`. `tokens.v` prints what V's scanner returns;
`run.vsh <base tree> <head tree> <planted tree>` builds each program. The planted tree is head
with the pending struct name cleared where the generic-call branch starts. Two programs
are not vfmt'ed on purpose: vfmt would join the header in `header_wrapped.v`, and would write the
literal in `struct_argument.v` otherwise than the rule quotes it.

The script was a shell script (`run.sh`) when it made `output_programs.txt`. It was converted to a
V script on 2026-12-17. Both were then run on macOS with the trees of the head, the base and, in
place of the planted tree, the head's parent `3437d5be48`; given the same temporary folder, they
printed the same 25 lines. The V script stops with exit 2 when a tree has no `vnew` or `timeout` is
missing; the old one printed `FAIL` rows.

| Claim (where) | Stands | Output line |
| --- | --- | --- |
| The scanner adds a `;` at a line break after a name, a number or a closing bracket (corpus row 1) | yes | `output_tokens.txt`: the `inserted at a line break after` line |
| A header with a line break after a call's argument has three `;` (SKILL.md Angle A, corpus row 1) | yes | `line break after an argument: 3`, beside `header on one line: 2` |
| With it the loop variable keeps its type after the loop, on base too (corpus row 1) | yes | `output_programs.txt`, `header_wrapped.v`: base and head fail, the C backend prints `0 1 w`; on one line head prints it too |
| A statement on the line after the body is met as the scanner's `;` (SKILL.md Angle J, corpus row 2) | yes | the `token after the brace` lines for `*p = 1` and `(word()).len` |
| `z := ident(Foo{num: 2})` takes the type `ident` (SKILL.md Angle A, corpus row 3) | yes | `struct_argument.v`: base and head fail on the undeclared type `ident`, the planted tree prints 2 |

## Blind pass

An agent told nothing of the findings ran `/vreview` from this rev's `SKILL.md`, without the
"Missed on" sentences above and without the corpus, on `233101293b`. A search of its tool calls
found none that named the round's output, the corpus or the skill's worktree.

| Confirmed finding (lens, line) | Blind report | Result |
| --- | --- | --- |
| A header whose `;` count is not two never registers the loop's local (types, 1686) | F4, with programs on base, head and C | caught |
| The same from the scanner's added `;` (consistency, 1699) | F4 and F9 | caught |
| The same, and no test has a wrapped header (tests, 1694) | F4 and F8 | caught |
| The comment on what follows a body is wrong, and two rows never reach their token (consistency, 2166) | F7 and F9, with the token printed | caught |
| A struct literal in a generic call's argument records the wrong type (types, 1739) | F6b, with a program and the cause | caught |

It also reported four that its own runs call regressions from base and the round had not: F1 (a
range end's type read from the first token of its value), F2 (more tokens that can follow a
header's closing brace), F3 (a statement on the body's line starting with `*`), and F5 (a
directory build that now refuses a generic with several type parameters).
