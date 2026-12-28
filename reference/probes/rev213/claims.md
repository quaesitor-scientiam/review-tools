# rev 213 claims

`copy_cipher.v` and `copy_poly1305.v` copy a value in `main`. Each was run with `-nocache
-autofree` on Windows 11 (amd64) by the compiler of vlang/v `e71b694280`, once with that commit's
modules (`_base.txt`) and once with those of the reviewed commit `337beb818b` (`_head.txt`).
Control: the two key stream lines of the base run are equal. Paths and notices are cut out.

| Claim (where) | Stands | Output line |
| --- | --- | --- |
| `d := *c` of a cipher compiled on base (SKILL.md G, corpus, changelog) | yes | `copy_cipher_autofree_base.txt`: `exit 0` |
| Head refuses it under `-autofree` (corpus, changelog) | yes | `copy_cipher_autofree_head.txt`: `exit 1` |
| The same for a Poly1305 value (this file) | yes | the two `copy_poly1305` files |
