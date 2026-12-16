#!/bin/bash
# trace: row 'i386|shld|rsym, eax, 32': writes p.i386.v with `add va, 1 / shld rsym, eax, 32 / adc wb, 0` (va u16, wb int); compiles with base and with the reviewed head (t_blind); then clang -c on the instruction alone
# controls: first two rows: 'amd64|shld|rbx, rax, 32' accepted by both; 'amd64|shld|rbx, rax, 64' rejected by both
export V_C_ERROR_BUG_REPORT_DISABLED=1
BASE=$1; CHANGE=$2 # the two compilers
D=$(mktemp -d)
while IFS='|' read -r a m ops; do f=$D/p.$a.v
 printf 'fn main() {\n\tmut va := u16(1)\n\tmut wb := int(1)\n\tasm %s intel {\n\t\tadd va, 1\n\t\t%s %s\n\t\tadc wb, 0\n\t\t; +r (va)\n\t\t  +r (wb)\n\t}\n}\n' $a "$m" "$ops" > $f
 printf '%s: %s %s |' $a "$m" "$ops"
 for n in base blind; do c=$BASE; [ $n = blind ] && c=$CHANGE; timeout -k 5 60 $c -os linux -arch $a -cc clang -gc none -o $D/o.c $f >$D/l 2>&1 </dev/null; r=$?; w=$(grep -m1 -o 'sets [0-9]*-bit flags' $D/l); [ $r = 0 ] && v=accepted || v="rejected ($w)"; [ $n = blind ] && n='reviewed change'; printf ' %s: %s |' "$n" "$v"; done
 t=$a; [ $a = amd64 ] && t=x86_64; printf '.intel_syntax noprefix\n%s %s\n' "$m" "$ops" > $D/x.s
 if clang --target=$t-linux-gnu -c $D/x.s -o $D/x.o 2>$D/e; then echo ' clang: assembles'; else echo " clang: $(grep -m1 -o 'error:.*' $D/e)"; fi
done <<'ROWS'
amd64|shld|rbx, rax, 32
amd64|shld|rbx, rax, 64
amd64|shl|rsym, 32
amd64|shr|rsym, 32
amd64|rol|rsym, 32
i386|shl|rsym, 32
amd64|shld|xsym, rax, 32
amd64|shld|rsymb, rax, 32
amd64|shrd|rsymb, rax, 32
i386|shld|ebx, eax, 32
i386|shld|xsym, eax, 32
i386|shld|rsym, eax, 32
i386|shrd|rsym, eax, 32
ROWS
