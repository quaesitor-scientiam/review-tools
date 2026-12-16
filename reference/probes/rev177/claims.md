# rev 177 claims

Run on macOS (arm64) with the diff the adversarial round reviewed: vlang/v commit `30cd2267a3`
plus the uncommitted change of branch `asm-intel-ptr-shift-width`.

| Claim (where) | Stands | Output line |
| --- | --- | --- |
| Before this rev `vprobe mutate` listed no mutant for either fold (corpus row) | yes | `output_old_generator_list.txt`: 19 mutants, none drops `to_lower_ascii()` |
| It now lists both, and the one on the size keyword survives (corpus row) | yes | `output_new_generator_run.txt`: 21 mutants, row 12 (`ptr`) killed, row 13 (the keyword) SURVIVED |
| Without the fold on the keyword a valid shift of a `QWORD PTR` operand by 32 is refused (SKILL.md, page, corpus row) | yes | `output_bug_refuses_valid_code.txt`: the same test passes with the fold and fails on that row without it |
| `DWORD PTR` gives "not a 64-bit size" with the fold and without it (SKILL.md, page, corpus row) | yes | the `SHR DWORD PTR [rdi], 32` row of the test passes in the run of row 13, where no test fails |
| A string that ends in a backslash hid the clauses after it (changelog) | yes | `test_scanners_read_on_after_a_string_that_ends_in_a_backslash` fails on the old scanners; not in this folder |

## Blind pass

A subagent told nothing of the finding ran `/vreview` from this rev's `SKILL.md` on the reviewed
diff, with the "Missed on" sentences of the new text, the corpus, the page and the one test line
that quotes the reviewed code left out.

| Finding | Result | Passage of its report |
| --- | --- | --- |
| No uppercase row for a 64-bit size keyword, so the fold on the keyword is untested | caught | F2 (a), CONFIRMED, "Rule: Angle J, rev 177": "The only uppercase row is `DWORD`, which is not in the list, so the answer is the same either way"; it names the row `'SHL QWORD PTR [rdi], 32': false` |
