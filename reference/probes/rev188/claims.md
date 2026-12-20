# rev 188 claims

Source: vlang/v PR 35178, adversarial rounds 1 and 2 of 2026-12-18. `reviewed.patch` on vlang
commit `213f56f0a5` is the state round 1 reviewed; both problems of round 2 are in it too.

- `sharing.vsh gcc clang`, run in Ubuntu WSL on amd64 with GCC 16.2.0 and clang 24.0.0:
  `output_sharing.txt`
- `mutants.vsh <tree>`, run on macOS arm64: `output_mutants.txt`

| Claim | Output | Row |
| --- | --- | --- |
| the probe sees four fit and five not (controls) | output_sharing.txt | `four_outputs` PASS, `five_outputs` FAIL at every level |
| an in-out output and a fixed input of its variable share from `-O1` up, with both compilers | output_sharing.txt | `inout_and_fixed_input_same_variable` |
| with all 15 general registers in use GCC refuses that pair, clang does not | output_sharing.txt | `all_15_inouts_and_fixed_input_same`, with `all_15_inouts` as its control |
| they do not share with another variable read from memory | output_sharing.txt | `inout_and_fixed_input_other_variable` |
| GCC gives an equal literal 5 the in-out output's register from `-O1` up, clang at `-Os` and `-Oz` only | output_sharing.txt | `inout_holding_5_and_literal_5`, with `_literal_6` as its control |
| an `int` literal 5 shares with a 64-bit variable holding 5 in no build | output_sharing.txt | `inout_holding_5_and_int_literal_5` |
| for 2 to the 32 both do from `-O1` up | output_sharing.txt | `inout_and_literal_both_2_to_the_32`, with `inout_2_to_the_32_and_next_literal` as its control |
| with a value read from memory neither does, at any level | output_sharing.txt | `inout_of_unknown_value_and_literal_5` |
| the refused block builds from `-O1` up with both compilers and gives the right result | output_sharing.txt | `same_variable_runs` RIGHT, with `same_variable_wrong` as its control |
| the block that the wrong index refuses is valid: GCC builds it from `-O1` up | output_sharing.txt | `constant_then_two_equal_literals` |
| the planted bugs are seen (controls) | output_mutants.txt | `none` SURVIVED, `limit_off` KILLED |
| the place in the kept list for the position passes, deleting the advance does not | output_mutants.txt | `index_of_the_kept_list`, `index_never_advances` |
| with the place in the kept list, that valid block is refused | output_mutants.txt | `index_of_the_kept_list` REFUSES valid, `none` accepts valid |
| both defaults changed pass | output_mutants.txt | `output_default`, `input_default` |
| an in-out output fixed to one register, not held, passes | output_mutants.txt | `fixed_inout_not_held` |
| `== 'amd64'` at the call passes | output_mutants.txt | `one_name_of_the_target` |
| the literal read before the fixed register passes | output_mutants.txt | `literal_before_fixed` |
| the two bugs `vprobe` plants at that branch are killed | output_mutants.txt | `vprobe_drops_the_clause`, `vprobe_drops_the_write` |
