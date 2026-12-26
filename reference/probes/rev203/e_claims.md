# rev 203 claims

`e_run.vsh` builds the detector of commit `a25934e` and two mutants of it, and runs the original and
each mutant on an input built to tell them apart (macOS arm64). Output: `e_output_run.txt`. The
fourth blind pass is a subagent report and is not in this folder; its counts (12 of 14 in full, 2
in part, none missed) are counted from that report by hand.

| Claim (where) | Stands | Output line |
| --- | --- | --- |
| The mutant that drops `!` from the sentence ends is not equivalent (corpus, rule, page) | yes | `e_output_run.txt`, input a: `orig` prints `§6.1 ... ok`, `no_bang` prints `§6.1 ... FLAG` |
| No fixture of the 88 holds a sentence that ends in `!` (corpus, rule, page) | yes | `e_output_run.txt`: `fixtures at a25934e with a sentence that ends in "!": 0` |
| The mutant that drops `.all_before(' ')` changes the exit from 1 to 0 on a name line with spaces after the number (corpus) | yes | `e_output_run.txt`, input b: `orig` exit 1 with a FLAG, `no_tail` exit 0 |

These files, prefixed `e_`, were first in `reference/probes/rev199`; the branch's revs are folded into
one, and the recorded output files were not edited, so they keep the old numbers and paths.
