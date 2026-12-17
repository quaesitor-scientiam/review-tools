#!/bin/bash
# trace: prints one instruction per line: prefix x mnemonic x operand x count; shld/shrd get a source register
# controls: the first two lines are `nop` (must be refused) and `xor ebx, ebx` (must be accepted)
echo "nop"; echo "xor ebx, ebx"
while read -r c; do
 for p in "" "rex.w " "rex.b " "rex " "REX.W "; do
  for m in sal sar shl shr rol ror; do
   while IFS= read -r o; do echo "$p$m $o, $c"; done <<'O'
bl
bx
ebx
rbx
r9d
%ebx
(ebx)
(rbx)
byte ptr [rdi]
word ptr [rdi]
dword ptr [rdi]
DWORD PTR [rdi]
qword ptr [rdi]
mmword ptr [rdi]
long ptr [rdi]
dword ptr fs:[rdi]
dword ptr sym
qword ptr sym[rip]
O
  done
  for m in shld shrd; do for o in "ebx, ecx" "rbx, rcx" "[rdi], cx" "[rdi], ecx" "[rdi], rcx"; do echo "$p$m $o, $c"; done; done
 done
done <<'C'
1
31
32
33
63
64
0
00
01
032
037
040
077
0100
0140
C
