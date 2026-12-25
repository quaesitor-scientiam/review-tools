# rev 198 claims

Builds: `builds.txt` (WSL Ubuntu, upstream vlang/v with and without the fix). `vtip` is base,
`vnew` has the fix, `vorder` is the fix with its `map__get` branch turned off (the round-1
lowering), `vpart` is the fix where only the first part of the top-level statements gets entry
declarations. Programs: `top_level.v` (round 1), `order.v` and `dir.v` (round 2).

| claim | where | output line |
|---|---|---|
| base `-prod` reads `22 140721681827680` for keys written 11 and 22 | SKILL.md rev 198, corpus row | `out_vtip_prod.txt` line 1 |
| base ASan reports stack-use-after-scope | SKILL.md rev 198, corpus row | `out_vtip_asan.txt` line 2 |
| with the fix both builds print `11 22` | changelog | `out_vnew_prod.txt`, `out_vnew_asan.txt` line 1 |
| the round-1 lowering reads 0 where base reads 100, key inserted on the left | SKILL.md, corpus row, panel | `out_vorder_order_prod.txt` line 1, `out_vtip_order_prod.txt` line 1 |
| the round-1 lowering reads 0 where base reads 100, map grown on the left, `-prod` and ASan | SKILL.md, corpus row, panel | line 2 of `out_vorder_order_prod.txt`, `out_vorder_order_asan.txt`, `out_vtip_order_prod.txt` |
| a version that declares only the first part reads `11 140734780096768` under `-prod` | SKILL.md, corpus row, panel | `out_vpart_dir_prod.txt` line 1 |
| that version under ASan reports stack-use-after-scope | SKILL.md, corpus row, panel | `out_vpart_dir_asan.txt` line 24 |
| the fix prints `11 22` for `dir.v` and 100 for both `order.v` lines | changelog | `out_vnew_dir_prod.txt`, `out_vnew_order_prod.txt` |
