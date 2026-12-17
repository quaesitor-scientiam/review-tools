# rev 181 claims

`run.vsh <base tree> <head tree>` builds each program here with FastC of base and of head and with
the stock C backend, and runs it. The recorded run was on macOS 27 (arm64): base is vlang/v
`575d7159e3`, head the same commit with the uncommitted change the round reviewed. Output:
`output_run.txt`. Controls: `plain` is ok in all three, `refused` fails in all three.

`output_mutant.txt` is the change's own test and `pointer_arm.v` on head, on head with one planted
bug, and on head with the fix switched off. The planted bug and the switched-off fix were edits by
hand in a copy of the tree.

| Claim (where) | Stands | Output line |
| --- | --- | --- |
| A struct `if` with a call that never returns beside `continue` does not compile on head (SKILL.md J, corpus, changelog) | yes | `nested_struct`: `have 'int' and 'struct Ss'` |
| A string arm fails the same way, and so does `break` (corpus) | yes | `nested_string`, `nested_break` |
| An `or` block with a struct fails the same way beside `return` (SKILL.md J lists the place) | yes | `or_struct` |
| Base fails on all of these too (corpus) | yes | `assignment to void expression` |
| An integer outer arm hides it (SKILL.md J, page) | yes | `nested_int`: ok on head |
| One level deep the change is right (SKILL.md J) | yes | `one_level`: ok on head |
| With the pointer dropped from the type of the zero the test passes and a `&Ss` arm does not compile (SKILL.md J, corpus, page) | yes | `output_mutant.txt`: test exit 0, `struct Ss *` and `struct Ss` |
| Only `fail`, one arm of `chain` and `main` print (SKILL.md I, corpus) | yes | read in the test of the reviewed change; its program is not in this folder |
| The inline passes' probes held no `continue` or `break` (SKILL.md J, corpus) | yes | a search of the 126 probe programs of those passes; they are not in this folder |
| `break` beside `return` fails on base without the call, `break` beside `break` builds there (SKILL.md J) | yes | `twin_break_return`, `twin_break_break` |

## Blind passes

Each pass was one subagent that was told nothing of the findings, with this rev's `SKILL.md` minus
the "Missed on" passages of its bullets, which name them. The bullets that stay still describe this
kind of change closely.

| Confirmed finding | Pass 1 (first draft) | Pass 2 (two bullets reworked) | Pass 3 (the three Kinds lines) |
| --- | --- | --- | --- |
| The call beside an arm that leaves, as an arm of a struct or string `if` | in part: the `break` form run and named, and not counted as a finding; the `or` block form is a finding | caught: `break`, `continue`, the `or` block, struct and string | caught, both orders, `break`, `continue`, `or` block |
| No test for a pointer and other kinds | caught, with the pointer mutant | missed: probed some eighty kinds, all pass, no gap reported | caught: five kinds sent by the test, some thirty by probes only, three wrong-type mutants survive |
| The false test comment | missed: "Test comments: match the code" | caught, the sentence quoted | caught, the sentence quoted |

Pass 1 reported four more defects that no round had found. The two bullets it fell short of were
reworked after it: a comment row quotes its sentence and the rows are counted, and a failing row of
the kind the change is for is a finding whatever a twin does.

Pass 2 ran with that text. After it the Kinds part got its three lines, and pass 3 ran
with the text of this rev, except the "Missed on" passages and line breaks.
