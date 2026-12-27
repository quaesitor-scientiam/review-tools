# rev 205 claims

`server_handshake_round1.vsh <checkout>` plants each wrong version in a disposable copy of the code
that adversarial round 1 read, runs the handshake test, and then sends the inputs no test sent.
That code was never committed: it is vlang/v commit `a926f47b40` with the round's working tree on
top, rebuilt from what the round's agents printed. The four edited files have the git checksums of
the printed diff, the new files the recorded lengths, and the three test files pass. The
certificates were made again by that tree's own script. Output: `output_macos.txt`. Controls: the
code as it is passes, a server without its cipher suite check fails; a valid hello is accepted, one
without the server's signature scheme gives 0x128, `sha1.pem` is refused.
`output_vprobe_macos.txt` is `vprobe mutate` with the mutants of the two new kinds only: 36 on the
four handshake files, 47 on three merged files. It was recorded with an earlier form of the
first-entry edit (see its header) and not rerun. All ran on macOS 27 (arm64).

| Claim (where) | Stands | Output line |
| --- | --- | --- |
| A hello without extensions gets decode_error, 0x132 (SKILL.md E, corpus) | yes | `A1 no extensions field` |
| A hello that offers compression gets illegal_parameter, 0x12f (SKILL.md E, corpus) | yes | `A1 old client, compression [0,1]` |
| A 32-byte session ID on an old hello gets unexpected_message (SKILL.md E, corpus) | yes | `S4 old client, 32-byte session ID: 0xa`, alert 10 |
| A SHA-1 certificate signed by another key is taken when its two names are equal, and refused when they differ (SKILL.md G16, corpus) | yes | `A2 same_name.pem: accepted`, `A2 sha1.pem: refused` |
| Two shares for one group are refused before `select_key_share` (SKILL.md I, corpus) | yes | `A3 two shares for one group: 0x12f`; the parser's check is by reading |
| `new` takes ALPN names of 0 and 256 bytes (SKILL.md I, corpus) | yes | `S1`, the rows of 0 and 256 bytes |
| One PEM block with two certificates is loaded as one (SKILL.md I, corpus) | yes | `S2`: `accepted, entries 1` |
| The checks left out for the second hello, and the first hello's parameters kept, pass (SKILL.md J, corpus) | yes | `planted: offer of a second hello not checked`, `planted: first hello kept` |
| Sending the first certificate only passes (SKILL.md J, corpus) | yes | `planted: first certificate only` |
| Looking at the first listed version only passes, and the same for the cipher suites is caught (SKILL.md J, corpus) | yes | `planted: first version only`; vprobe's row for `hello.cipher_suites` is KILLED |
| The client's Finished can be left out of the transcript (SKILL.md J, corpus) | yes | `planted: client Finished not added` |
| `vprobe mutate` plants the last two by itself (SKILL.md J, corpus, changelog) | yes | the only two survivors of the first table |
| RFC 9846 obsoletes RFC 8446 (changelog, rfc-texts/README.md) | yes | the header of `skills/code-review/rfc-texts/rfc9846.txt`, July 2026 |

The two survivors in the second table are in vlang/v's merged `transport_parameters.v`: no test reads
the encoded `stateless_reset_token` or `retry_source_connection_id` back. No rule rests on them.

## Blind pass

One Sonnet agent, told nothing of the ten findings, reviewed the code of round 1 with the rules of
this rev, their "Missed on" texts removed. It caught 4, one in part, and missed 5:

| Finding | Result |
| --- | --- |
| an old client without extensions, or with compression, gets another check's error | caught |
| an old client with a 32-byte session ID gets another check's error | caught |
| "self-signed" decided by equal names | caught |
| the doc of `select_key_share` for an input that never gets there | missed |
| checks tested in the first state only | in part: the kept values, not the checks |
| a chain of one certificate in every test | missed |
| TLS 1.3 never listed after another version | caught |
| ALPN names of 0 and 256 bytes | missed |
| two certificates in one PEM block | missed |
| an append that nothing reads | missed: found, and filed as a limit |

The three lists of Angle J and the sentence on dropped lines in hard rule 4 were written after it.
On the same code the first form of the three commands printed 50, 42 and 9 lines (not rerun since they changed), with the places of the findings missed except
the append, which the mutation run shows. A second pass was stopped before it had a result, so no
blind pass has confirmed them. The five missed findings are not taught.
