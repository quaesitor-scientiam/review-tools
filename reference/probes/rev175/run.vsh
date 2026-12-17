// Which shift counts two V compilers take for one that masks to 0, beside what clang assembles.
// trace: row 'i386|shld|rsym, eax, 32': writes p.i386.v with `add va, 1 / shld rsym, eax, 32 /
//        adc wb, 0` (va u16, wb int); compiles with base and with the compiler of the change; then
//        clang -c on the instruction alone
// controls: first two rows: 'amd64|shld|rbx, rax, 32' accepted by both; 'amd64|shld|rbx, rax, 64'
//           rejected by both
// Usage: v run.vsh <base compiler> <compiler of the change>
// Converted from run.sh, which made output_shifts.txt. Needs clang and timeout (Linux or macOS).
import os

const rows = [
	'amd64|shld|rbx, rax, 32',
	'amd64|shld|rbx, rax, 64',
	'amd64|shl|rsym, 32',
	'amd64|shr|rsym, 32',
	'amd64|rol|rsym, 32',
	'i386|shl|rsym, 32',
	'amd64|shld|xsym, rax, 32',
	'amd64|shld|rsymb, rax, 32',
	'amd64|shrd|rsymb, rax, 32',
	'i386|shld|ebx, eax, 32',
	'i386|shld|xsym, eax, 32',
	'i386|shld|rsym, eax, 32',
	'i386|shrd|rsym, eax, 32',
]

// fail ends the run with exit 2 after a line on stderr.
@[noreturn]
fn fail(why string) {
	eprintln('run: ${why}')
	exit(2)
}

// flags_text returns the first `sets <digits>-bit flags` of `log`, or '' when there is none. A
// rejected program with nothing between the parentheses was refused for another reason.
fn flags_text(log string) string {
	for part in log.split('sets ')[1..] {
		bits := part.all_before('-bit flags')
		if bits.len < part.len && bits.bytes().all(it.is_digit()) {
			return 'sets ${bits}-bit flags'
		}
	}
	return ''
}

// verdict compiles the program at `path` to C for `arch` with `compiler`.
fn verdict(compiler string, arch string, path string, work string) string {
	res := os.exec(['timeout', '-k', '5', '60', compiler, '-os', 'linux', '-arch', arch, '-cc',
		'clang', '-gc', 'none', '-o', os.join_path(work, 'o.c'), path])
	return if res.exit_code == 0 { 'accepted' } else { 'rejected (${flags_text(res.output)})' }
}

// clang_verdict assembles `instruction` alone with clang for `arch`.
fn clang_verdict(instruction string, arch string, work string) !string {
	source := os.join_path(work, 'x.s')
	os.write_file(source, '.intel_syntax noprefix\n${instruction}\n')!
	target := if arch == 'amd64' { 'x86_64' } else { arch }
	res := os.exec(['clang', '--target=${target}-linux-gnu', '-c', source, '-o',
		os.join_path(work, 'x.o')])
	if res.exit_code == 0 {
		return 'assembles'
	}
	for line in res.output.split_into_lines() {
		if line.contains('error:') {
			return 'error:${line.all_after_first('error:')}'
		}
	}
	return ''
}

// probe prints one line per row, with its files in `work`.
fn probe(base string, change string, work string) ! {
	for row in rows {
		parts := row.split('|')
		arch, instruction := parts[0], '${parts[1]} ${parts[2]}'
		path := os.join_path(work, 'p.${arch}.v')
		os.write_file(path, 'fn main() {\n\tmut va := u16(1)\n\tmut wb := int(1)\n\tasm ${arch} intel {\n\t\tadd va, 1\n\t\t${instruction}\n\t\tadc wb, 0\n\t\t; +r (va)\n\t\t  +r (wb)\n\t}\n}\n')!
		on_base := verdict(base, arch, path, work)
		on_change := verdict(change, arch, path, work)
		println('${arch}: ${instruction} | base: ${on_base} | reviewed change: ${on_change} | clang: ${clang_verdict(instruction, arch, work)!}')
	}
}

if os.args.len != 3 {
	fail('usage: v run.vsh <base compiler> <compiler of the change>')
}
for tool in ['timeout', 'clang'] {
	os.find_abs_path_of_executable(tool) or { fail('${tool} is not on PATH') }
}
for compiler in os.args[1..] {
	if !os.is_file(compiler) || !os.is_executable(compiler) {
		fail('no compiler at ${compiler}')
	}
}
os.setenv('V_C_ERROR_BUG_REPORT_DISABLED', '1', true)
work := os.join_path(os.vtmp_dir(), 'rev175_run_${os.getpid()}')
os.mkdir_all(work) or { fail('cannot make ${work}: ${err}') }
mut why := ''
probe(os.abs_path(os.args[1]), os.abs_path(os.args[2]), work) or { why = err.msg() }
os.rmdir_all(work) or { eprintln('run: ${work} stays: ${err}') }
if why != '' {
	fail(why)
}
