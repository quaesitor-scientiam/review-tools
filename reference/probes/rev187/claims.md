# rev 187 claims

Round: vlang/v branch claude/quic-linear-key-share-check, adversarial round 1, 2026-12-19 (2 finders,
3 refuters per finding). The server prefers X25519 over secp256r1 (share choice and the group a
HelloRetryRequest asks for).

| Claim | Output file | Result |
| --- | --- | --- |
| the test file passes unchanged | output_priority_mutants.txt, row `none` | exit 0 (control, known pass) |
| a planted error fails it | output_priority_mutants.txt, row `known-fail` | exit 1 (control, known fail) |
| swapping the preference in the share choice passes it | row `swap-share-pref` | exit 0 |
| swapping the preference in the requested group passes it | row `swap-hrr-pref` | exit 0 |
| the old search does not list "I did not craft keys", the new one does | output_search_pattern.txt | `OLD: 0`, `OLD+ADD: 1`, with a known-match and two more control rows |
| each set-aside entry has `untried_input` in properties and in required | output_schema.txt | `"untried_input":{"type":"string"` and `"required":["what","why_dropped","ran","untried_input"]` |

The pattern added to hard rule 5 is `new_pattern.txt`:

`|(did|does|was) not (craft|try|build|run|test|measure|check|force)|never (crafted|tried|tested|run|measured)`

Blind pass of the rev, given only the last sentence of the set-aside entry: it caught the missing
preference test and missed the other defect, building a different input from the one the entry
meant. Report: not stored (it quotes the entry). The rule added after it is in hard rule 5 and in
Step 4 of adversarial-review.
