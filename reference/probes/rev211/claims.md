# rev 211 claims

`attention_probe_test.v` is copied to `nn/layers/` of a vlang-science/vtl tree and run with
`v test`, with `VR_OUT` naming the output file and `VR_TREE` the label of the tree. It prints what
the attention layer gives for f32 input. `output_windows.txt` holds its run in three trees: base
(`18169e8`), the commit the round reviewed (`cad85ae`) and the fix (`2141faf`), on Windows 11
(amd64) with V 0.5.3 `74cec6a`, tcc and VSL's pure-V BLAS. Controls: the `plain` row is the same in
all three trees; the `overflow` row is NaN in the reviewed commit only.

| Claim (where) | Stands | Output line |
| --- | --- | --- |
| Scores beyond the f32 range: base gave finite output, the commit NaN (SKILL.md J, corpus, changelog) | yes | `base_18169e8 overflow`, `reviewed_cad85ae overflow` |
| The fix gives base's output again for that input (this file) | yes | `fix_2141faf overflow` |
| Cancelling terms: a weight of 0.37754068 on base and 0.5 since (SKILL.md J) | yes | the three `cancel` rows |
| No pass before the round ran a value outside the f32 range (SKILL.md J, corpus, changelog) | by a search | the session's transcript first holds `1e20` after the round began; another spelling of such a value was not searched for |

OpenBLAS, Linux and macOS were not run for this rev.

## Blind pass

One Sonnet agent, told nothing of the finding, reviewed `cad85ae` against `18169e8` from plain
copies of the two trees, with the rules of this rev and the "Missed on" text of the new bullet
removed. It had no git history, no transcript and no access to the fix.

| Finding | Result |
| --- | --- |
| f32 scores beyond the f32 range give NaN where base was finite | caught: its first finding, with three inputs run on base and head (one: tokens of 1e20, a key weight that flips one sign, base finite and head NaN), and the new bullet named as the rule behind it |

The rule's wording names an f64 loop that becomes an f32 BLAS call, which is this change, so the
catch shows less than it would for a rule worded further from the case. After the blind pass a
review of this rev sharpened three sentences of the bullet (the values are listed with the type
that held them, the rows join the variation table, and any row where base and head differ is a
finding); the changed wording had no blind pass of its own. The same pass reported
the cancelling row, a NaN in the backward pass and five other candidates under other rules; none
of those was checked by a refuter, and none is counted here.
