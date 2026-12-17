#!/bin/bash
# trace: $1 = a copy (no .git) of the text round 2 reviewed, $2 = base checkout, $3 = work folder. Part 1 builds one program per shift with each compiler; part 2 edits the suffix branch, builds nothing, runs the test file (a test compiles the checker it tests)
# controls: part 1 `nop` must be refused and `xor rbx, rbx` accepted by both; part 2 `unchanged` must pass, `no suffix is 64-bit` must fail
C=$1; B=$2; D=$3; mkdir -p "$D"; export V_C_ERROR_BUG_REPORT_DISABLED=1
verdict() { # compiler folder, program
 if (cd "$1" && timeout -k 10 90 ./vnew -arch amd64 -o "$D/x.c" "$2") > "$D/l" 2>&1; then echo accepted; else echo "refused: $(grep -m1 'error:' "$D/l" | sed 's/.*error: //' | cut -c1-90)"; fi; }
while IFS= read -r i; do
 cat > "$D/p.v" <<V
fn main() {
	mut narrow := u16(1)
	mut ptr := u64(1)
	asm amd64 intel {
		add narrow, 1
		$i
		setc al
		; +r (narrow)
		  +r (ptr)
		; ; rax
	}
	println(narrow)
}
V
 echo "$i | base: $(verdict "$B" "$D/p.v") | text of round 2: $(verdict "$C" "$D/p.v")"
done <<'ROWS'
nop
xor rbx, rbx
shl [rdi + ptr], 32
shl dword ptr [rdi], 32
ROWS
F=vlib/v/types/checker_asm.v; cd "$C" || exit 1; cp $F "$D/orig.v"
plant() { # name, perl edit
 cp "$D/orig.v" $F; perl -0pi -e "$2" $F; n=$(diff "$D/orig.v" $F | grep -c '^>')
 timeout -k 10 300 ./vnew vlib/v/types/checker_asm_intel_test.v > "$D/t" 2>&1; r=$?
 echo "planted: $1 | lines changed $n | test file $([ $r = 0 ] && echo passes || echo "fails: $(grep -o 'fn test_[a-z_]*' "$D/t" | sort -u | tr '\n' ' ')")"; cp "$D/orig.v" $F; }
plant 'unchanged' ''
plant 'no suffix is 64-bit' 's/return name\[name\.len - 1\] == `q`/return false/'
plant 'the branch open to names that start with sh only' "s/(\tif )(name !in inline_asm_intel_shifts && name !in inline_asm_intel_rotates \{)/\$1name.starts_with('sh') && \$2/"
plant 'the rotates clause widened, so that roll does not enter' 's/name !in inline_asm_intel_rotates \{/name#[..3] !in inline_asm_intel_rotates {/'
