# rev 203 claims

`run.vsh` runs `detect_cited_sections --rfc rfc9846.txt` on the test file of vlang/v head
`73a48df3b4` with base `18d83f6eea`, on macOS arm64. Output: `output_run.txt`. Fixtures of the
detector: `tests/detect_cited_sections/known_bad/rfc_*` and `known_good/rfc_cites_ok`, run by
`v tests/run_fixtures.vsh detect_cited_sections` (88 passed with the change, 434 for the whole suite; `vprobe mutate` on the detector: 227 mutants, 14 survivors all filed equivalent, 1 not compiling covered by a hand mutant).
`output_workflow_excerpts.txt` holds lines of the workflow result that the corpus rows quote.

| Claim (where) | Stands | Output line |
| --- | --- | --- |
| The guard `name_len == 0 && name_type == 0` covers the name types 2 to 255 and `name_type != 1` survived (corpus, SKILL.md J) | yes | `output_workflow_excerpts.txt`, first and second excerpt |
| `session_id_len == 1` survived both test files (corpus, SKILL.md J) | yes | third excerpt |
| The rows read `err.msg()` and none `err.code()` (corpus, SKILL.md J) | yes | fourth excerpt |
| The comment of finding 5 is flagged, its corrected wording is not | yes | `output_run.txt`: head 1 `FLAG` line, corrected 0 `FLAG` lines (rev 204: both runs exit 1 for `not checked:` lines of other RFCs, so the probe counts `FLAG` lines) |

This folder was `reference/probes/rev195`. The branch's revs moved up by 8 because `main` took revs of its own; the
recorded output files were not edited and keep the old numbers and paths.
