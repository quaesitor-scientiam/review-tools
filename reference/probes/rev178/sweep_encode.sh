#!/bin/bash
# trace: reads the list on fd 3 (base64 in the script), assembles all lines in one file with a label per line; lines `as` refuses are found from its error lines, dropped, and the file is assembled again; prints `n|text` of objdump per accepted line
# controls: nop and xor lines must decode as such; the count of listed lines + refused lines must equal the input
d=$(mktemp -d); cd $d || exit 1
base64 -d > ins.txt <<'B64'
@@B64@@
B64
(echo ".intel_syntax noprefix"; cat ins.txt) > a.s
timeout 60 as a.s -o a.o 2> e </dev/null
grep -o '^a.s:[0-9]*: Error' e | cut -d: -f2 | sort -un > bad
awk 'NR==FNR{b[$1]=1;next} FNR==1{print;next} {if(FNR in b) print "# bad"; else print "L" (FNR-1) ": " $0}' bad a.s > b.s
timeout 60 as b.s -o b.o 2> e2 </dev/null; echo "second pass errors $(grep -c Error e2), refused $(wc -l < bad)"
objdump -d --no-show-raw-insn b.o | awk '/^[0-9a-f]+ <L[0-9]+>:/{gsub(/.*<L|>:/,""); n=$0; next} n!=""&&/^ /{sub(/^ *[0-9a-f]+:[ \t]*/,""); print n "|" $0; n=""}'
rm -rf $d
