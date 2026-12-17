#!/bin/bash
# trace: each row: arch | V variable name of the second operand | instruction; built to C by base and by the final text
# controls: `nop` refused and `xor eax, eax` accepted by both
W=$1; B=$2; D=$3; export V_C_ERROR_BUG_REPORT_DISABLED=1
v() { if (cd $1 && timeout -k 10 90 ./vnew -arch $2 -o $D/$3.c $D/p.v) > $D/l 2>&1; then echo A; elif grep -q "observed later" $D/l; then echo R; else echo "O $(grep -m1 error: $D/l | cut -c1-110)"; fi; }
n=0
while IFS='|' read -r a name i; do n=$((n+1))
 cat > $D/p.v <<V
fn main() {
	mut narrow := u16(1)
	mut $name := i64(1)
	asm $a intel {
		add narrow, 1
		$i
		setc al
		; +r (narrow)
		  +r ($name)
		; ; rax
		  rdi
	}
	println(narrow)
}
V
 [ $a = i386 ] && sed -i '' 's/i64(1)/int(1)/; s/; ; rax/; ; eax/; s/  rdi$/  edi/' $D/p.v
 echo "$a $name | $i | base $(v $B $a b$n) | final $(v $W $a f$n)"
done <<'ROWS'
amd64|w|nop
amd64|w|xor eax, eax
amd64|dx|shr (dx), 32
amd64|dx|shr dx, 32
amd64|dx|shr %%edx, 32
amd64|w|shr (dx), 32
amd64|w|shr (ebx), 32
amd64|w|shr [rdi + ptr + qword ptr 8], 32
amd64|w|rold ebx, 5
amd64|w|shld ebx, 32
amd64|w|shl ebx, cl
i386|w|nop
i386|w|rolb (rbx), 32
i386|w|rolb rbx, 32
i386|w|shl (rbx), 32
i386|w|shl (ebx), 32
ROWS
