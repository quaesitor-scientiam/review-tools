# rev 209 claims

`c_run.vsh` lists, from a text of an RFC, the forms the rev 209 detector (commit `a25934e`) did not
handle, and runs the detector of that commit and of commit `d0c8d43` on four fixtures (macOS arm64).
Output: `c_output_run.txt`. The blind pass itself is a subagent report and is not in this folder; its
numbers (8 of 14 caught, one in part) are counted from that report by hand in the table of the
corpus rows and the page: caught are the cites of another RFC and with no RFC, the quote in a
trailing comment or a string, the unpaired quote mark, the colon and bracket forms, the stops of
the clause, the header with spaces after the number, a word only in a heading and `!`; missed are
a quote broken at a hyphen (`pre-` at the end of a line, `shared` on the next), an unnumbered
heading (`Author's Address`), a message in a file that does not end in `.md` read without
`--prose`, a section number that is the prefix of another (`6.1` beside `6.10`) and a file with no
`Request for Comments:` line (`!=` on the number, `if false` for the missing line).

| Claim (where) | Stands | Output line |
| --- | --- | --- |
| The forms are listed from a copy with a command (rule, corpus) | yes | `c_output_run.txt`, the two `census` lines: sample 1, 1, 1; RFC 9846 has 39 hyphen-ended lines and unnumbered column-0 lines |
| A quote broken at a hyphen was flagged by the rev 209 detector (corpus) | yes | `c_output_run.txt`, `rfc_hyphen_quote_good`: old exit 1 `FLAG ... not in the cited section`, current exit 0 |
| An unnumbered heading ended no section on rev 209 (corpus) | yes | `c_output_run.txt`, `rfc_unnumbered_heading_ends_section_bad`: old exit 0, current exit 1 |
| `RFC 9846 section 6.2 (Error Alerts) says zebras are fatal.` printed ok on rev 209 (corpus, rule) | yes | `c_output_claims_2026-12-27.txt`: `rev 209: exit 0 ... ok`, `now: exit 1 ... FLAG ... zebras` |
| `zebra alerts are in RFC 9846 section 6.2 and fatal.` printed ok on rev 209 (corpus, rule) | yes | `c_output_claims_2026-12-27.txt`: `rev 209: exit 0 ... ok`, `now: exit 1 ... FLAG ... zebra` |
| `nature` passed on `signatures` on rev 209 (page, corpus) | yes | `c_output_claims_2026-12-27.txt`, the `defines nature` line: `rev 209: exit 0`, `now: exit 1` |

`c_claims.vsh` builds the detector of commit `2115557` from `git show` and that of commit `d0c8d43`,
then runs both on five one-line comments (macOS arm64). Controls: `lists the error alerts` exits 0 on
both and `lists the zebra alerts` exits 1 on both.

These files, prefixed `c_`, were first in `reference/probes/rev197`; the branch's revs are folded into
one. The recorded output files were not edited, so they keep the old numbers and paths: the rows
above that name `rev 209:` are read in `c_output_claims_2026-12-27.txt`, run with the detector of commit `d0c8d43`.

The `Output:` file named at the top was recorded with an earlier detector. The run of the detector
of commit `d0c8d43` is `c_output_run_2026-12-27.txt`; it differs in the wording of the `ok` rows only.
