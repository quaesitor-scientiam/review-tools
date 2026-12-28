# rev 210 claims

`f_run.vsh` builds the detector of commit `09d3c1b` (rev 210), that of commit `d0c8d43`, and this one
with the first version rule put back, and runs them on small inputs (macOS arm64). Output:
`f_output_run.txt`.

| Claim (where) | Stands | Output line |
| --- | --- | --- |
| Before that fix the detector exits 0 on a false quote in a bare line of a block comment (rule, page, corpus) | yes | `== block old: exit 0`; `block new` has a `FLAG` |
| Before that fix the detector exits 0 on a false quote behind a V string that holds a double quote (rule, page, corpus) | yes | `== vstring old: exit 0`, 0 checks |
| Before that fix the detector exits 0 on a curly-quoted false quote and on one under four words (rule, page, corpus) | yes | `== curly old: exit 0`, `== short old: exit 0` |
| Before that fix the detector exits 0 on the later numbers of `section 6.2 and 9.9`, `6.2/9.9` and `6.2, 9.9 and 8.8` (rule, corpus) | yes | `== list old`, `== slash old`, `== commas old`: exit 0 |
| Rev 210 reports 0 checks for `RFCs 9846 and 5246` (corpus) | yes | `== plural old: exit 0` |
| A quote under two cited sections that one holds was ok for both (corpus) | yes | `== two old`: two ok rows, exit 0 |
| After the RFC of an earlier sentence changed, the quote was not checked and its row said it was (corpus) | yes | `== carried old: exit 0`, no `quote` row |
| The first version rule also quieted `PSK 4.2.11`, `TLS, 7.1`, `TLS 1.3 and 7.1` and `HTTP 6.1` (rule, page, corpus) | yes | the four `broad: exit 0` blocks; each `new` block lists the number |
| Backslash quotes around a root reach the program as part of the path (corpus) | yes | `== backslash quotes reach the program` |

The last four inputs of `f_run.vsh` are what the second `/vreview` pass found in the first second
look, which was never committed. Its own output on them is recorded in `f_output_751378a.txt`.

| Claim (where) | Stands | Output line |
| --- | --- | --- |
| A false quote in curly single marks around an apostrophe exited 0 (rule, page, corpus) | yes | `f_output_751378a.txt` `== apostrophe: exit 0`; `apostrophe new` lists it |
| A changed quote over three sentences was hidden by the base copy (rule, corpus) | yes | `f_output_751378a.txt` `== middle: exit 0`; `middle new` lists two sentences |
| A cite printed ok for the quote of another comment (rule, page, corpus) | yes | `f_output_751378a.txt` `== other: exit 0`; `other new` has `not checked` on line 1 |
| A Latin-1 byte beside a quote mark crashed the run (rule, corpus) | yes | `f_output_751378a.txt` `== latin1`, `V panic`; `latin1 new` lists the sentence |
| A text quoted with U+2019 alone is left out (rule, page) | yes | `== u2019 new: exit 0`, 0 checks |
| Fixtures `rfc_mark_apostrophe`, `rfc_mark_middle_sentence`, `rfc_ok_other_comment` and `rfc_mark_latin1` hold these four (corpus) | yes | `v tests/run_fixtures.vsh detect_cited_sections` passes them; they failed on tree 751378a |

These files, prefixed `f_`, were first in `reference/probes/rev200`; the branch's revs are folded into
one, and the recorded output files were not edited, so they keep the old numbers and paths.

The `Output:` file named at the top was recorded with an earlier detector. The run of the detector
of commit `d0c8d43` is `f_output_run_2026-12-27.txt`; it differs in the wording of the `ok` rows only.
