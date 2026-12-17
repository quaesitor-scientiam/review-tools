# rev 178 claims

The reviewed texts are the uncommitted change of vlang/v branch `asm-intel-ptr-shift-width` on commit
`c1ea4a66c1`, as adversarial rounds 2 and 3 read it. Encodings come from GNU as 2.46, runs from an AMD
Ryzen 9 5900X; V's verdicts come from macOS (arm64), checker only.

The six scripts were shell scripts (`.sh`) when they made these outputs. They were converted to V
scripts on 2026-12-17, and each old script was run beside its conversion:

- `gnu_as_and_cpu` and `parentheses_gcc` (Ubuntu WSL) printed the same lines, which are also the
  recorded ones; `sweep_list` printed the same 8,852 lines, and `sweep_encode` the same 7,293.
- `parentheses_probes` (16 lines) and `r2_probes` (8 lines) printed the same on macOS. The reviewed
  texts are in no commit, so the base was `c1ea4a66c1` and the other tree `5d85d96925`, changed so
  that the line `r2_probes` edits is there; several verdicts are therefore not the recorded ones.

`sweep_encode.vsh` takes the list as a file; the old script held a placeholder that the list was
put into. `parentheses_probes.vsh` writes its i386 programs itself, where the old one used a form
of `sed` that only macOS takes. A missing tool or tree ends each script with exit 2.
`sweep_compare.awk` is as it was.

| Claim (where) | Stands | Output line |
| --- | --- | --- |
| `shl [rdi + ptr], 32` with an operand named `ptr`: base accepted it, round 2's text refused it (Angle A, page, corpus) | yes | `output_round_2_text.txt`, row 3; `nop` and `xor` are the controls |
| Both wrong versions of the suffix branch passed every test (Angle J, page, corpus) | yes | `output_round_2_text.txt`, the last two `planted` rows; `no suffix is 64-bit` fails two tests, so the run can fail |
| 61 planted bugs, one equivalent survivor (Angle J, corpus) | yes, from the record | `output_review_record.txt`, not rerun |
| `rex.w shr dword ptr [rdi], 32` is a 64-bit shift; base accepted it, round 3's text refused it (Angle K, page, corpus) | yes | `output_sweep.txt`, `rex.w shr dword` row; on the CPU `rex.w shl dword ptr [rdi], 32` in `output_gnu_as_and_cpu.txt` gives `m=100000000` |
| With `rex.w` a byte shift keeps 8 bits (Angle K) | yes | `output_gnu_as_and_cpu.txt`: `rex.w shl byte ptr [rdi], 32` leaves CF and `m` as they were |
| 205 rows right on base and wrong on both reviewed texts, 0 after the fixes (Angle K, page, corpus) | yes | `output_sweep.txt`, the three count lines |
| The earlier sweep had 4,176 rows, with no prefix and no octal count (Angle K, corpus) | yes | `output_review_record.txt` for the count; `earlier_sweep_test.v.txt` is its program: registers only, decimal counts, judged by the reviewer's own rule for the width |
| `032` is 26, read as 32: base accepted it on memory, round 3's text refused it; `040` was accepted by both (hard rule 5, page, corpus) | yes | `output_sweep.txt`, the two octal rows; the encodings show `0x1a` and `0x20` |

## Blind pass

A subagent told nothing of the findings ran `/vreview` from this rev's `SKILL.md` on the text round 2
reviewed, which holds all four defects. The sentences about this branch, the corpus, the page and the
probes of revs 177 and 178 were left out of its copy. Hard rule 5 stood there in an earlier wording
("a value whose readings differ in the result"), corrected while the pass ran.

| Finding | Result | Passage of its report |
| --- | --- | --- |
| A word named `ptr` in the address taken for the size keyword | caught, with another input | finding 5, "neighbours in a word list are not neighbours in the text": `shr [rdi + ptr + qword ptr 8], 32` |
| No test for suffixed rotates, `sal` and `sar` | caught for the rotates | finding 8: a wrong version that ignores the suffix of a rotate passes all tests; missing row `rolw [rdi], 32`. It does not name `sal` or `sar` |
| `rex.w` ignored | caught | finding 2, "each prefix the parser strips is a row" |
| `032` read as 32 | caught | finding 1, credited to Angles J and K, not to hard rule 5 |

So the pass shows the new Angle A, J and K bullets at work. It does not show the new hard rule 5 text,
because its copy held no recorded limit to rerun.

The pass also found two defects no round had: a name in parentheses is read as a register though it is
a V operand (`shr (dx), 32`) or, on i386, a symbol (`rolb (rbx), 32`). Both were reproduced on the text
after round 3's fixes and confirmed with gcc and GNU as (`output_parentheses.txt`). The sweep of this rev had passed that
text, since it held one target and no such name; step 1 of the Angle K bullet asks for both since.
