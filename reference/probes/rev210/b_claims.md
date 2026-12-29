# rev 210 claims

`b_run.vsh` builds the detector of rev 210 (commit `a25934e`), the same with `.all_before(' ')` taken
out of its name line, and the detector after the round, and runs each on the fixtures that show a
finding (macOS arm64). Output: `b_output_run.txt`. `b_mutants.vsh` plants the 50 wrong versions of
`b_mutants.tsv` in a scratch tree and runs the fixtures of the detector there (`b_output_mutants.txt`):
the unchanged detector passes 125, every one of the 50 fails at least one fixture. The patterns are
written against the detector as that round left it (commit `2115557`, where a run of its probe gave
the same 50 on 2026-12-26). The reader has since been rewritten and some no longer apply (`NO CHANGE`). The whole suite
(`v tests/run_fixtures.vsh`): 471 passed, 0 failed. `b_output_workflow_excerpts.txt` holds the
confirmed list of the adversarial round as the workflow returned it.

| Claim (where) | Stands | Output line |
| --- | --- | --- |
| `RFC 9846 section 6.1: zebra quokka numbers.` printed ok on rev 210 and was flagged after the round (corpus, SKILL.md). The detector of commit `d0c8d43` lists it `not checked`, for it has no claim verb, and flags `... numbers are.` | yes | `b_output_run.txt`, `rfc_colon_form_bad`: old exit 0 `ok (words found; ...)`, new exit 1 `FLAG`; `b_output_run_2026-12-27.txt`, the same case with `are` |
| A cite of another RFC printed `RESULT: 0 check(s) against RFC 9846, none flagged.` on rev 210 (corpus) | yes | `b_output_run.txt`, `rfc_cite_other_rfc_not_checked`: old exit 0; new exit 1 `not checked: cites RFC 9001, the file is RFC 9846` |
| An odd number of quote marks made the prose a quote on rev 210 (corpus) | yes | `b_output_run.txt`, `rfc_odd_quote_marks_not_checked`: old `quote "disk. RFC 9846 section 6.1:" \| FLAG` |
| Without `.all_before(' ')` every cite is dropped and the run reports 0 checks (corpus) | yes | `b_output_run.txt`, `rfc_header_spaces_after_number`, third block |
| The round confirmed 14 of 14 candidates, 13 by 3 of 3 refuters and one by 2 of 3 (corpus, page) | yes | `b_output_workflow_excerpts.txt`, `votes KKK` 13 times and `votes KRK` once |
| Each of the 50 planted wrong versions fails a fixture | yes | `b_output_mutants.txt`, 50 lines `KILLED` |

These files, prefixed `b_`, were first in `reference/probes/rev196`; the branch's revs are folded into
one. The recorded output files were not edited, so they keep the old numbers and paths.
`b_output_run_2026-12-27.txt` is the run of the detector of commit `d0c8d43`.
The `Output:` file named at the top is an earlier run of an earlier detector.
