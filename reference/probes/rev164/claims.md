# rev 164: each claim about V, and the probe output it was pasted from

The probes are in this folder: `values.v` (values on -native and under the C backend), `types.v`
(the checker's type of each expression). Outputs: `output_amd64.txt` and its rerun `output_amd64_v2.txt` (WSL Ubuntu, amd64; v2 adds the u16 rows, the does-not-fit literals, the `sizeof` code, the test gate and the PR 1 builder.v blob 194197e59e37),
`output_arm64.txt` (macOS arm64, gumpy@192.168.50.250), `output_v3.txt` and `output_round.txt` (the fourth-pass records, `fit.v`), and `output_code.txt` (code at the reviewed
commit), `output_test_file.txt` (the reviewed commit's test file), `output_lit_spelling.txt`
(`lit_spelling.v`: `(u32(0) - one) >> 31` as the skill writes it, and the `values.v` spelling) and
`output_gate_types.txt` (the checker's types printed by `gate4_types.v` and `gate5_types_b.v`;
`gate5_types.v` is the first version, which base refuses for its two shift rows), and
`output_expr_lit.txt` (`expr_lit.v`: the type of an expression of literals and its value on -native)
and `output_shift_type.txt` (`shift_type.v`: the checker's type of a shift of literals, alone and beside each operand type). Builds:
- base: vlang 704ce5b0.
- reviewed: 3490a2fa, the commit adversarial round 1 reviewed.
- fix: 3490a2fa plus the uncommitted PR 1 change. On WSL it is shown as `vnative (3490a2fa)`; on
  the Mac it is `v (8e9ebdc2e8, M vlib/v/ssa/builder.v)`.
- C: the C backend of base, run with `v run`.

| # | Claim in the rev 164 text | Where | Probe output | Holds |
|---|---|---|---|---|
| 1 | `x + one` with `x` u8 is u8 | SKILL Angle A | `x + one: u8` | yes |
| 2 | a literal and a parenthesised literal beside u8 keep u8 | SKILL Angle A | `x + 1: u8`, `x + (1): u8` | yes |
| 3 | `u8(255) + -1` is `int`, beside u16 too; `u32(7) + -1` is `u32` | SKILL Angle A, card, panel, row 2 | `u8(255) + -1: int`, `u16(3) + -1: int`, `u32(7) + -1: u32` | yes |
| 4 | `sizeof(T)` and `__offsetof` are u32; a char literal is a rune; an enum value has its enum's type; a cast literal the cast's type | SKILL Angle A, card, panel | `sizeof(u8): u32`, `__offsetof(S, b): u32`, `` `a`: rune``, `Color.red: Color`, `u16(1): u16` | yes |
| 5 | `is_integer_literal_expr` knows literal nodes, parentheses and a sign | row 2 | `output_code.txt`: `.int_literal`, `.paren`, `.prefix` with `.plus`/`.minus` | yes |
| 6 | the 32-bit sibling branch coerces every non-literal operand to its checker type | SKILL Angle A, row 2 | `output_code.txt`: `if !lhs_literal { lhs = b.coerce_numeric_value(lhs, b.global_constant_type(lhs_id)) }`, the same for rhs; "when the builder has the checker (the driver passes it)": `output_code.txt`, the driver's three `ssa.build_with_options(..., pre_tc, ...)` calls and `pre_tc := types.TypeChecker.new(a)` | yes |
| 7 | `int(c - 48)` with c 47: reviewed 255, base and C -1 | SKILL Angle J (J1), row 1, panel J1, changelog | amd64: base -1, reviewed 255, C -1 | yes |
| 8 | `i64(x + 1)` with x 255: reviewed 0, base and C 256 | SKILL Angle J (J1), row 1, changelog | amd64: base 256, reviewed 0, C 256 | yes |
| 9 | `u16(x * 2)` with x 200: reviewed 144, base and C 400 | row 1 | amd64: base 400, reviewed 144, C 400 | yes |
| 10 | with no cast, `x + 1` passed to an i64 parameter or returned as i64 gave 0 | SKILL Angle J, row 1, changelog | amd64 reviewed: passed 0, returned 0 (base and C 256) | yes |
| 11 | `1000 + (x + 1)` gave 1000 | SKILL Angle J, row 1 | amd64 reviewed: 1000 (base and C 1256) | yes |
| 12 | `arr[x + 1]` read element 0 instead of 256 | SKILL Angle J, row 1, changelog | amd64 reviewed: 0 (base and C 256) | yes |
| 13 | `(u32(0) - one) >> 31` gave 4294967295 on base and the reviewed commit, 1 under C; `sizeof(u8)` the same | SKILL Angle A (`u32(0)`), row 2 (`u32(x)`), panel A (`u32(x) - one`, `u32(x) - sizeof(u8)`), changelog (2) | amd64: base 4294967295, reviewed 4294967295, C 1, for both; `output_named_const.txt` for the `u32(x)` spelling, on base, reviewed, the fix and C; `output_lit_spelling.txt` for the `u32(0)` spelling as written: base 4294967295, reviewed 4294967295, C 1, for both | yes |
| 14 | `byte_eq(3, 3)` built with `-b arm64` from base printed -1; 1 with the fix and under C | SKILL Angle J (J2), row 3, panel J2, changelog (3) | arm64: base -1, fix 1, C 1 | yes |
| 15 | the reviewed commit's only test, gated `$if linux && amd64`, passes with 0 asserts on macOS arm64 | SKILL Angle J, row 3 | arm64: `0 asserts \| main.test_native_untyped_literal_does_not_widen_narrow_arithmetic()` | yes |
| 16 | a literal outside an 8- or 16-bit operand type's range makes the result `int` (`u8(255) + -1`, `x + 256`, `i8(3) + -129`, `i8(3) + 128`); `i8(3) + -128` is `i8`; `u32(7) + -1` is `u32` | SKILL Angle A, card, panel, row 2 | v2: `u8(255) + -1 (cast form): int`, `x + 256: int`, `x * 300: int`, `i8(3) + 200: int`, `i16(3) + 40000: int`, `u16(3) + 65536: int`; controls `x + 255: u8`, `i8(3) + -1: i8`, `u32(7) + 4294967296: u32`; v3: `i8(3) + -128: i8`, `i8(3) + -129: int`, `i8(3) + 127: i8`, `i8(3) + 128: int`, `i16(3) + -5: i16`, `i16(3) + -40000: int` | yes |
| 17 | a u16 operand with a literal: `int(h - 48)` with h u16 47 gave 65535 on the reviewed commit, -1 on base and C | SKILL Angle J, row 1, changelog (1) | v2 amd64: base -1, reviewed 65535, C -1; `h + 1` returned as i64 with h 65535: base 65536, reviewed 0, C 65536 | yes |
| 18 | `sizeof` is built as an `i64` constant and the 64-bit branch reads the width of the value built | SKILL Angle A, row 2, changelog (2) | v2: `return b.m.get_or_add_const(b.i64_type, '${size}')` at builder.v:11585-11601, and `lhs_value_type := b.value_type(lhs)` at 13622 | yes |
| 19 | the test's casts are `int((u32(x ^ y) - 1) >> 31)`, `u32(x ^ y)` and `i64(1)`, and none holds a u8 or u16 operand with a literal in a wider slot (its one u8 operation, `(x - 1) >> 7` in `narrow_u8`, returns u8); it is gated `$if linux && amd64` | casts: SKILL J1, row 1; gate: SKILL J2, row 3, card J2, panel J2, changelog | `output_test_file.txt` (the whole file, `git show 3490a2fa:vlib/v/gen/amd64/native_untyped_literal_width_test.v`): lines 19, 29, 37-38, 47 | yes |
| 20 | the arm64 "with the reworked fix" build is PR 1's builder.v | SKILL Angle J, row 3 | v2: WSL vnative and Mac ~/vrev_scratch/v builder.v blob both 194197e59e37 | yes |
| 21 | 8 confirmed in 3 classes (4, 3, 1) | hard rule 3, changelog, rows | `round1_confirmed.md` (copied from the workflow results): run 1 confirmed 6 (robustness: J1, A; sibling-parity: A, J1; tests: A, J2), correctness rerun confirmed 2 (J1, J1); J1 = 4, A = 3, J2 = 1 | yes |
| 22 | each of the 8 findings was confirmed by 3 of 3 refuters | SKILL Angle A, J1 and J2 bullets, rows 1-3, changelog | `output_round.txt`: 8 rows, each `votes=3 refuted=0` | yes |
| 23 | the commit said the literal now matches the checker and the C backend | row 1, changelog, J1 bullet | v3: `git log -1 3490a2fa`: "An untyped literal now takes the other operand's type, matching the checker and the C backend." | yes |
| 24 | builder.v is used by the arm64 backend too | SKILL J2 bullet, row 3, panel J2, changelog | v3: `git grep "import v.ssa" 3490a2fa -- vlib/v/gen/arm64`: atomic.v, cshim.v, export_abi.v, gen.v, ... | yes |
| 25 | the reviewed commit has one test (one file, one test function) | SKILL J2 bullet, row 3, panel J2, changelog | v3: `git show --stat 3490a2fa`: 2 files, one of them the test; one `fn test_` at line 18 | yes |
| 26 | the file the Mac ran with 0 asserts is the reviewed commit's test | J2 bullet, row 3 | v3: blob `b4e32b59c293` for `3490a2fa:vlib/v/gen/amd64/native_untyped_literal_width_test.v` and for the Mac's copy | yes |
| 27 | the 32-bit branch coerces to the checker type | Angle A bullet, row 2 | v3: `global_constant_type` returns `b.ssa_type_from_checker_type(b.tc.resolve_type(id))` (builder.v:1732 at 3490a2fa) | yes |
| 28 | an expression of literals is untyped (a shift too), beside an 8- or 16-bit operand a shift or bitwise expression makes the result `int`, beside u32 the result is u32, and head widens `(u32(x) - (1 + 1)) >> 31` and `(u32(x) - (1 << 1)) >> 31` | Angle A bullet, card, panel, row 2 | `output_shift_type.txt`: `1 << 2: int literal`, `8 >> 1: int literal`, `x + (1 << 2), x u8: int`, `x + (8 >> 1), x u8: int`, `x + (2 * 3), x u8: u8`, `x + (7 & 3), x u8: int`, `x + (7 | 1), x u8: int`, `x + (7 ^ 1), x u8: int`, `x + (~1), x u8: int`, `x + (7 % 3), x u8: u8`, `x + (3 - 1), x u8: u8`, `h + (1 << 2), h u16: int`, `s + (1 << 2), s i8: int`, `w + (1 << 2), w u32: u32`; `output_expr_lit.txt`: `type x + (1 + 1), x u8: u8` on every build, `sub_infix` and `sub_shift ... x 0:` 4294967295 on base and reviewed -native, 1 under C | yes |

Controls held on every build: `byte_eq(3, 4) = 0` everywhere, and `int(c - 48)` is -1 under C.
Rows 13 and 14 also show what PR 1 leaves open. The fix still gives 4294967295 for `one` and
`sizeof` on both targets, which is Finding 2, disclosed in the PR 1 text.
