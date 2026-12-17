// Whether two V compilers take a shift of a name in parentheses for one that sets the flags.
// trace: each row: arch | V variable name of the second operand | instruction; built to C by base
//        and by the final text. Row 'i386|w|nop' declares `mut w := int(1)`, clobbers eax and reads
//        edi, where an amd64 row has i64, rax and rdi
// controls: `nop` refused and `xor eax, eax` accepted by both
// Usage: v parentheses_probes.vsh <tree of the final text> <base tree> <work folder>
//   Both trees have a built ./vnew. The generated C stays in the work folder.
// Converted from parentheses_probes.sh, which made the first 16 lines of output_parentheses.txt.
// Needs timeout (Linux or macOS).
import os

const rows = [
	'amd64|w|nop',
	'amd64|w|xor eax, eax',
	'amd64|dx|shr (dx), 32',
	'amd64|dx|shr dx, 32',
	'amd64|dx|shr %%edx, 32',
	'amd64|w|shr (dx), 32',
	'amd64|w|shr (ebx), 32',
	'amd64|w|shr [rdi + ptr + qword ptr 8], 32',
	'amd64|w|rold ebx, 5',
	'amd64|w|shld ebx, 32',
	'amd64|w|shl ebx, cl',
	'i386|w|nop',
	'i386|w|rolb (rbx), 32',
	'i386|w|rolb rbx, 32',
	'i386|w|shl (rbx), 32',
	'i386|w|shl (ebx), 32',
]

// fail ends the run with exit 2 after a line on stderr.
@[noreturn]
fn fail(why string) {
	eprintln('parentheses_probes: ${why}')
	exit(2)
}

// program returns a V program that runs `instruction` between an add on a 16-bit operand and a
// read of the carry flag, with `name` as the second operand.
fn program(arch string, name string, instruction string) string {
	typ, acc, reg := if arch == 'i386' { 'int', 'eax', 'edi' } else { 'i64', 'rax', 'rdi' }
	return 'fn main() {
	mut narrow := u16(1)
	mut ${name} := ${typ}(1)
	asm ${arch} intel {
		add narrow, 1
		${instruction}
		setc al
		; +r (narrow)
		  +r (${name})
		; ; ${acc}
		  ${reg}
	}
	println(narrow)
}
'
}

// verdict builds p.v of `work` to C with ./vnew of `tree`: A when it is accepted, R when it is
// refused for the flags, else O and the first error.
fn verdict(tree string, arch string, out string, work string) string {
	os.chdir(tree) or { fail('cannot enter ${tree}: ${err}') }
	res := os.exec(['timeout', '-k', '10', '90', './vnew', '-arch', arch, '-o',
		os.join_path(work, '${out}.c'), os.join_path(work, 'p.v')])
	if res.exit_code == 0 {
		return 'A'
	}
	if res.output.contains('observed later') {
		return 'R'
	}
	errors := res.output.split_into_lines().filter(it.contains('error:'))
	return 'O ${(errors[0] or { '' }).limit(110)}'
}

if os.args.len != 4 {
	fail('usage: v parentheses_probes.vsh <tree of the final text> <base tree> <work folder>')
}
os.find_abs_path_of_executable('timeout') or { fail('timeout is not on PATH') }
final_tree := os.abs_path(os.args[1])
base_tree := os.abs_path(os.args[2])
work := os.abs_path(os.args[3])
for tree in [final_tree, base_tree] {
	if !os.is_executable(os.join_path(tree, 'vnew')) {
		fail('no vnew in ${tree}')
	}
}
os.setenv('V_C_ERROR_BUG_REPORT_DISABLED', '1', true)
os.mkdir_all(work) or { fail('cannot make ${work}: ${err}') }
for i, row in rows {
	parts := row.split('|')
	arch, name, instruction := parts[0], parts[1], parts[2]
	os.write_file(os.join_path(work, 'p.v'), program(arch, name, instruction)) or {
		fail('cannot write p.v: ${err}')
	}
	on_base := verdict(base_tree, arch, 'b${i + 1}', work)
	on_final := verdict(final_tree, arch, 'f${i + 1}', work)
	println('${arch} ${name} | ${instruction} | base ${on_base} | final ${on_final}')
}
