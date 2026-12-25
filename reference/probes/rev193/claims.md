# rev 193 claims

Round: vlang/v branch `claude/key-wiping-aes`, adversarial round 1, 2026-12-23, on commits
`4c1bb9bc74` to `fe3f8c73c9` (base `7859cd0995`). Run on Windows x86-64 with `run.vsh` and the
branch's own compiler, default C compiler (tcc).

| Claim | Output | Result |
| --- | --- | --- |
| free on the original, then a copy made before goes on with zero keys | outputs/runs.txt, `copy_after_orig` | `c4735e...` instead of `d3585c...`, exit 0, in default, `-gc none`, `-prealloc` |
| free on a copy, then the original goes on with zero keys | same, `orig_after_copy` | `c4735e...`, exit 0, same modes |
| freeing both handles corrupts the heap under `-gc none` | same, `h_gcnone both` | exit -1073740940 (0xC0000374) |
| under `-ownership` the copy keeps its own unwiped keys | same, `h_ownership copy_after_orig` | `d3585c...` |
| `-autofree` frees a returned copy and the original goes on with zero keys | same, `af5_autofree ret` and `af5_autofree.c` | `c4735e...`; the C holds `aes__AesCipher__free(&x);` |
| E(K,J0) and the rejected message's tag stay on the heap after free | same, `gcmscan` rows | `encrypt` 0001, `decrypt_bad` 0011; controls `nothing` 0000, `control` 0111 |
| the key-scan test fails its two controls under `-prealloc` | outputs/tests.txt | `test_key_scan_sees_the_round_keys` and `test_gcm_free_releases_the_cipher` fail |

Not run here: that H follows from E(K,J0) and the public tag is by reading (GHASH is a polynomial in
H with known coefficients). That the three scans pass with a no-op wipe under `-prealloc` was run by
the blind pass (its `mutants2.log`), not by `run.vsh`.

Blind pass (one subagent, 318,903 tokens, 2026-12-23) on `fe3f8c73c9`, with the rev 193 skill read
from disk and told nothing of the findings. It reported all four corpus rows of this rev, the heap-copy row in part (it judged the `gctr`
keystream copy as not needing a wipe; the user counted the row as caught on 2026-12-23), plus two
plausible ones (`-autofree` refuses some value copies that base built; a copied `AesGcm` panics).
It noted itself that the skill's new bullets name the shapes of the findings.
