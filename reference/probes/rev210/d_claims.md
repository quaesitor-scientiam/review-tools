# rev 210 claims

`d_run.vsh` runs the detector of commit `d0c8d43` on three one-line comments with the text of a small RFC (the
fixture `rfc_prefix_number_bad`, which has heading `6.10` and no heading `6.1`), and lists the
fixtures named for a prefix at commit `a25934e` and at `d0c8d43` (macOS arm64). Output:
`d_output_run_2026-12-27.txt` (`d_output_run.txt` is an earlier run of an earlier detector). The third blind pass is a subagent report and is not in this folder; its counts
(11 of 14 in full, 2 in part, 1 missed) are counted from that report by hand.

| Claim (where) | Stands | Output line |
| --- | --- | --- |
| A cite of `6.1` is flagged and a cite of `6.10` is ok when the text has only `6.10` (corpus, rule, page) | yes | `d_output_run.txt`: `section 6.1`: exit 1 `FLAG: no heading 6.1 in the file`; `section 6.10`: exit 0 `ok` |
| No fixture of the 88 at rev 210 is named for the pair (corpus) | yes | `d_output_run_2026-12-27.txt`: `fixtures named for a prefix at a25934e: 0` (rev 210 added `rfc_prefix_number_bad`: 1 at `d0c8d43`) |
| `section 6.1 and 6.2` checks only the first section | yes | `d_output_run_2026-12-27.txt`, third comment: a row for `§6.1`, and `6.2` listed as `not checked` |

These files, prefixed `d_`, were first in `reference/probes/rev198`; the branch's revs are folded into
one. The recorded output files were not edited, so they keep the old numbers and paths.
`d_output_run_2026-12-27.txt` is the run of the detector of commit `d0c8d43`.
