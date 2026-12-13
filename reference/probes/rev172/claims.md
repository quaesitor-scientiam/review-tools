# rev 172 claims

Runs on Windows (tcc, gcc fallback) on 2026-12-11, in the worktree of vlang branch
`fix-comptime-if-expr-defer` over `5ea103dc9a`. `mutants.vsh` applies one hand mutant, builds a
compiler from the mutated tree, runs the tests with it, and puts the file back.

The script was PowerShell (`mutants.ps1`) when it made these outputs. It was converted to a V
script on 2026-12-12; of the two, only the control rows (`NONE` and `D`) were then run side by
side, at `ca7ff5d76e`. Both printed `NONE: test exit 0` and `D: test exit 1` with the same three
lines but for the timings, and both left the tree unchanged. Mutants A, B, C and E were not run
again. Three things differ from the old script, each seen with a stand-in for `v_final.exe`: when
the compiler or the test program cannot be started, or a mutant's file cannot be read,
`mutants.vsh` prints that as the mutant's result and goes on, where the old script stopped with an
error (both put the file back); after `FAIL` it takes `test_` followed by an ASCII letter, where
the old one took any letter; and an argument it does not know, or an option name that is
shortened (`-Onl`), ends it with exit 2, where the old script took the shortened name.

| Claim | Where it stands | Output line behind it |
|---|---|---|
| With the loop-control defers disabled (`gen_loop_control_defers` emptied, mutant E), the round's tests pass and only the table test added after the round fails | SKILL.md Angle J, rev 172 first bullet; corpus row "a way out of a scope with no test" | `output_mutant_E_loop_control_defers_emptied.txt`: the only failing function is `test_every_value_kind_through_every_way_out_of_a_block` (`Message: int through break_: []`); `block_expr_defer_test.v` and `return_block_ending_in_none_test.v` are `OK` |
| Multi-return, array, map, function, interface and reference values work through the temporary on head | corpus row "a kind of type with no test through a new temporary" | `output_value_kinds_probe_gcc.txt`: on head multi `['d', 'after 1x']`, ref, iface, arr, map and fn all log `'d'` before `after`; base logs no `'d'` |
| The "no C type" error is pinned by a unit test | SKILL.md Angle J, rev 172 third bullet | `output_mutant_D_no_c_type_check_disabled.txt`: with the check disabled (mutant D) `block_expr_defer_test.v` fails at `assert false, 'expected an error ...'` |
| A `none` element of a multi-value return got a temporary of the generic Option on head before the fix (`__v_option _t1 = (__v_option_i64){.ok = false};`), which base compiled | SKILL.md Angle J, Kinds bullet sharpening; corpus row "a temporary typed from a value with no type of its own" | `output_multi_return_none.txt` (generated C before the fix, base run `p07 a=none b=2 log=['stmt']`, fixed run) |
