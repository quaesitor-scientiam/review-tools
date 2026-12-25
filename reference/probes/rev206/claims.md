# rev 206 claims

`run.vsh` runs the current detector on three one-line comments with the text of a small RFC (the
fixture `rfc_prefix_number_bad`, which has heading `6.10` and no heading `6.1`), and lists the
fixtures named for a prefix at commit `a25934e` and at `HEAD` (macOS arm64). Output:
`output_run.txt`. The third blind pass is a subagent report and is not in this folder; its counts
(11 of 14 in full, 2 in part, 1 missed) are counted from that report by hand.

| Claim (where) | Stands | Output line |
| --- | --- | --- |
| A cite of `6.1` is flagged and a cite of `6.10` is ok when the text has only `6.10` (corpus, rule, page) | yes | `output_run.txt`: `section 6.1`: exit 1 `FLAG: no heading 6.1 in the file`; `section 6.10`: exit 0 `ok` |
| No fixture of the 88 at rev 203 is named for the pair (corpus) | yes | `output_run.txt`: `fixtures named for a prefix at a25934e: 0` (rev 204 added `rfc_prefix_number_bad`: 1 at `HEAD`) |
| `section 6.1 and 6.2` reads only the first section (page, open item) | yes | `output_run.txt`, third comment: one row, `§6.1`, none for `6.2` |

This folder was `reference/probes/rev198`. The branch's revs moved up by 8 because `main` took revs of its own; the
recorded output files were not edited and keep the old numbers and paths.
