#!/bin/bash
# trace: a C operand named dx in parentheses, as V's C output writes it; then i386 lines with a symbol in parentheses
# controls: `shr ebx, 5` must encode, `shl foo bar, 5` must fail
d=$(mktemp -d); cd $d
printf 'void f(long v){__asm__ volatile(".intel_syntax noprefix\\n shr (%%V[dx]), 32\\n .att_syntax prefix\\n":[dx]"+r"(v)::"cc");}\n' > a.c
timeout 20 gcc -O2 -c a.c -o a.o </dev/null && objdump -d a.o | grep -i "sh[rl]"
for l in "shr ebx, 5" "shl foo bar, 5" "rolb (rbx), 32" "shl (rbx), 32" "shl (ebx), 32"; do printf '.intel_syntax noprefix\n%s\n' "$l" > x.s; if timeout 10 as --32 x.s -o x.o 2>e </dev/null; then echo "$l => $(objdump -d x.o | tail -1 | cut -f2-)"; else echo "$l => $(grep -m1 Error e)"; fi; done; rm -rf $d
