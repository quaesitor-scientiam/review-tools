# rev 210 claims

`a_run.vsh` runs `detect_cited_sections --rfc rfc9846.txt` on the test file of vlang/v head
`73a48df3b4` with base `18d83f6eea`, on macOS arm64. Output: `a_output_run.txt`. Fixtures of the
detector: `tests/detect_cited_sections/known_bad/rfc_*` and `known_good/rfc_cites_ok`, run by
`v tests/run_fixtures.vsh detect_cited_sections` (88 passed with the change, 434 for the whole suite; `vprobe mutate` on the detector: 227 mutants, 14 survivors all filed equivalent, 1 not compiling covered by a hand mutant).
`a_output_workflow_excerpts.txt` holds lines of the workflow result that the corpus rows quote.

| Claim (where) | Stands | Output line |
| --- | --- | --- |
| The guard `name_len == 0 && name_type == 0` covers the name types 2 to 255 and `name_type != 1` survived (corpus, SKILL.md J) | yes | `a_output_workflow_excerpts.txt`, first and second excerpt |
| `session_id_len == 1` survived both test files (corpus, SKILL.md J) | yes | third excerpt |
| The rows read `err.msg()` and none `err.code()` (corpus, SKILL.md J) | yes | fourth excerpt |
| The comment of finding 5 is flagged; a reworded comment, `gives the alert values`, is not | yes | `a_output_run_2026-12-27.txt`: head 1 `FLAG` line, `reworded` 0 `FLAG` lines, `vlang 15b2494ab7` 1 (the runs exit 1 for `not checked:` lines of other RFCs, so the probe counts `FLAG` lines) |

The detector flags two true wordings, since words are matched whole (commit `411827f`): `gives each
alert its value` for `value` (section 6 has `values` only), and vlang's own later comment (commit
`15b2494ab7`), `lists each alert with its number`, for `number`.

These files, prefixed `a_`, were first in `reference/probes/rev195`; the branch's revs are folded into
one. The recorded output files were not edited, so they keep the old numbers and paths.
`a_output_run_2026-12-27.txt` is the run of the detector of commit `d0c8d43`.
The `Output:` file named at the top is an earlier run of an earlier detector.
