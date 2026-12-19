# rev 185 claims

`server_handshake_round2.vsh <checkout>` plants each wrong version in a disposable copy of vlang/v
commit `4e445b2cc3` (branch `claude/quic-tls-server-handshake`), runs the three new test files, and
then sends the inputs no test sends to the code as it is. Output: `output_macos.txt`. Controls: the
code as it is passes all three; a server that always answers `hq-interop` fails one.
`output_vprobe_macos.txt` is `vprobe mutate` of this rev on the same commit, with the mutants of the
two new kinds only, for the four new files with code. Both ran on macOS 27 (arm64).

| Claim (where) | Stands | Output line |
| --- | --- | --- |
| `new` takes nil credentials and the first valid ClientHello ends the program with signal 11 (SKILL.md F, corpus, changelog) | yes | `input: nil credentials: new() takes them`, then `signal 11` |
| Freed credentials are taken and fail later with an internal error (corpus) | yes | `input: freed credentials: error 0x150` (0x100 and alert 80, internal_error) |
| `alpn_protocols[0]` in place of `common[0]`, and the same swap in EncryptedExtensions, pass all three files (SKILL.md J, corpus) | yes | `planted: server's first protocol`, both rows |
| `random.len < 32` in place of `random.len != 32` passes (SKILL.md J, corpus) | yes | `planted: random of 33 bytes taken`; mutant 14 survived |
| `der[..der.len - 2]` in place of `der[..der.len - 1]` passes (SKILL.md J, corpus) | yes | `planted: one byte after a certificate taken`; mutant 13 survived |
| The shipped code was right in those three (corpus) | yes | 33 bytes refused, 1 byte after a certificate refused, `hq-interop` negotiated |
| `vprobe` plants the two wrong versions by itself (SKILL.md J, corpus, changelog) | yes | mutants 13 and 14 of 22 |
| Only RFC 7301 says that the server's order decides (SKILL.md I, corpus) | by reading: RFC 7301 section 3.2 has "the server SHOULD select the most highly preferred protocol that it supports"; RFC 9001 section 8.1 asks for a negotiated protocol and names the alert, with no word on who picks | none |
| `detect_cited_sections` lists 60 citations of the commit, both halves of the sentence above on lines of their own (page, corpus) | yes | `output_citations_macos.txt`: 60 numbered lines, two with `[one of 2 in its sentence]` and `the server's order decides`. The added lines hold 58 sections, and two RFCs named without one |
