#!/bin/bash
# trace: part 1 assembles each line alone with GNU as (Intel syntax) and prints objdump's reading; part 2 builds a C program per line that sets CF, m=1 and rbx=1, runs the shift on m or rbx, prints CF after and the values
# controls: part 1 `shl foo bar, 5` must fail; part 2 `shl dword ptr [rdi], 32` must keep CF=1 m=1, `shl qword ptr [rdi], 32` must change m
d=$(mktemp -d); cd $d || exit 1
while IFS= read -r l; do
 printf '.intel_syntax noprefix\n%s\n' "$l" > x.s
 if timeout 10 as x.s -o x.o 2> e </dev/null; then r=$(objdump -d x.o | tail -1 | cut -f2-); else r="ERR $(grep -m1 Error e | sed 's/.*Error: //')"; fi; echo "as | $l => $r"
done <<'ROWS'
shl foo bar, 5
rex.w shr dword ptr [rdi], 5
REX.W shr dword ptr [rdi], 5
rex.wrxb shr dword ptr [rdi], 5
rex.b shr dword ptr [rdi], 5
rex.w shr word ptr [rdi], 5
rex.w shr byte ptr [rdi], 5
rex.w shl ebx, 5
rex.w shrl [rdi], 5
rex.wb shl ebx, 5
rex.rw shl ebx, 5
rex64 shr dword ptr [rdi], 5
rex.w shld [rdi], ebx, 5
shr dword ptr [rdi], 032
shr dword ptr [rdi], 040
shr dword ptr [rdi], 08
shr dword ptr [rdi], 00
shr dword ptr [rdi], 0
shll (rdi), 5
shlq (edi), 5
shl (rdi), 5
shl (edi), 5
ROWS
cat > t.c <<'C'
#include <stdio.h>
int main(void){ unsigned long m=1,b=1; unsigned char c;
__asm__ volatile(".intel_syntax noprefix\n stc\n " INS "\n setc %0\n .att_syntax prefix\n":"=a"(c),"+b"(b):"D"(&m):"memory","cc");
printf("CF=%d m=%lx b=%lx\n",c,m,b); }
C
while IFS= read -r l; do
 if timeout 20 gcc -O0 -DINS="\"$l\"" t.c -o t 2> e </dev/null; then echo "run | $l => $(timeout 5 ./t)"; else echo "run | $l => BUILD $(grep -m1 Error e)"; fi
done <<'ROWS'
shl dword ptr [rdi], 32
shl qword ptr [rdi], 32
rex.w shl dword ptr [rdi], 32
rex.w shl word ptr [rdi], 32
rex.w shl byte ptr [rdi], 32
rex.w shl byte ptr [rdi], 64
rex.w shl ebx, 32
rex.w shl bl, 32
rex.w rol byte ptr [rdi], 32
rex.b shl dword ptr [rdi], 32
shl dword ptr [rdi], 032
shl dword ptr [rdi], 040
shl dword ptr [rdi], 0100
shl qword ptr [rdi], 0100
shll (rdi), 32
ROWS
grep -m1 "model name" /proc/cpuinfo; rm -rf $d
