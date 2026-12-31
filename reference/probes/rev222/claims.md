# rev 222 claims

Both programs were built on macOS (arm64) with `-nocache` by four vlang compilers, one output file
each: `output_pre.txt` (the parent of `bf6fce6105`, the commit that caused the regression),
`output_base.txt` (`3b7f60c2da`, the branch base), `output_head.txt` (`4403121d90`, the commit the
adversarial round reviewed) and `output_fix.txt` (that commit plus the fixes, not yet committed).

| Claim (where) | Stands | Output line |
| --- | --- | --- |
| `ch <- x` in a generic function read back as `unknown interface value` (SKILL.md H, page, corpus row H) | yes, for a struct | `output_head.txt`: `struct: unknown interface value`; `output_base.txt`, arm64: `struct: Any(Sent{` |
| The same send of an array is not covered by the fix (this file) | yes, on every build | `array: unknown interface value` in all four files |
| A generic box of a fixed array alias printed garbage (SKILL.md B, page, corpus row B) | yes, on the C backend | `output_head.txt`: `Any([6158755168, 6158755168, 6158755760])` |
| The build before the regression printed `unknown interface value` for it (corpus row B) | yes | `output_pre.txt`: `unknown interface value` |
| The branch base does not build that program on the C backend (this file) | yes, with `-gc none` too | `output_base.txt`: `initialization of incomplete type` |
