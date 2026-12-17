// Prints the instruction list of the sweep, one per line: prefix x mnemonic x operand x count.
// shld and shrd get a source register.
// trace: count 1, prefix '' -> the six one-operand mnemonics on the 18 operands (`sal bl, 1`
//        first), then shld and shrd on the 5 pairs (`shld ebx, ecx, 1` first); then prefix 'rex.w '.
// controls: the first two lines are `nop` (must be refused) and `xor ebx, ebx` (must be accepted)
// Usage: v sweep_list.vsh > ins.txt
// Converted from sweep_list.sh, which printed the list of the recorded sweep.
const counts = ['1', '31', '32', '33', '63', '64', '0', '00', '01', '032', '037', '040', '077',
	'0100', '0140']
const prefixes = ['', 'rex.w ', 'rex.b ', 'rex ', 'REX.W ']
const operands = ['bl', 'bx', 'ebx', 'rbx', 'r9d', '%ebx', '(ebx)', '(rbx)', 'byte ptr [rdi]',
	'word ptr [rdi]', 'dword ptr [rdi]', 'DWORD PTR [rdi]', 'qword ptr [rdi]', 'mmword ptr [rdi]',
	'long ptr [rdi]', 'dword ptr fs:[rdi]', 'dword ptr sym', 'qword ptr sym[rip]']
const pairs = ['ebx, ecx', 'rbx, rcx', '[rdi], cx', '[rdi], ecx', '[rdi], rcx']

println('nop')
println('xor ebx, ebx')
for count in counts {
	for prefix in prefixes {
		for mnemonic in ['sal', 'sar', 'shl', 'shr', 'rol', 'ror'] {
			for operand in operands {
				println('${prefix}${mnemonic} ${operand}, ${count}')
			}
		}
		for mnemonic in ['shld', 'shrd'] {
			for pair in pairs {
				println('${prefix}${mnemonic} ${pair}, ${count}')
			}
		}
	}
}
