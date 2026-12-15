# rev 173 claims

Run on Windows, in a vlang worktree at the commit the adversarial round reviewed (rebuilt locally
as `47bfe2568d` over `f0f729dfa8`), by planting each form of the fix in
`vlib/v/verify/solver.v` and running `vlib/v/verify/solver_test.v`; for the row lines, the other
new rejection row was removed from the test file first. Output: `output_forms_on_subject.txt`.

| Claim (where) | Stands | Output line |
| --- | --- | --- |
| The CR LF only form passed all new tests (SKILL.md Angle J, changelog, corpus row 2) | yes | `form: CR LF only turned into a space -> exit=0 failing tests=[]` |
| The inline pass's two forms were killed: no fix, CR deleted (changelog, corpus row 2) | yes | `form: no CR handling ... failing tests=[test_counterexample_reads_crlf_solver_output]`; `form: CR deleted ... failing tests=[test_counterexample_rejects_wrong_or_extra_values]` |
| The Boolean row is rejected by every form, the fix removed included, so it kills nothing (SKILL.md, corpus row 1) | yes | the three `only the new row 'Boolean value after CR LF' kept: rejection test fails=False` lines |
| The CR-inside-a-value row is rejected with the fix removed, and kills only the form that deletes the CR (SKILL.md, changelog) | yes | `form: no CR handling ..., only the new row 'CR inside a value' kept: ... fails=False`; `form: CR deleted, only the new row 'CR inside a value' kept: ... fails=True` |

A first run of the row lines removed a row only when `, ` stood before or after it; `v fmt` had put
the second row on its own line, so that run kept both rows and its row lines were wrong. The
output file holds the rerun, which checks before each row line that only the named row is left.
