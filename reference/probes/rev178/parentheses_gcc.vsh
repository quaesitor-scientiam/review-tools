// What gcc and GNU as make of a name in parentheses.
// trace: a C operand named dx in parentheses, as V's C output writes it: gcc puts rdi there, so the
//        shift line of a.o reads `shr $0x20,%rdi`; then i386 lines with a symbol in parentheses
// controls: `shr ebx, 5` must encode, `shl foo bar, 5` must fail
// Usage: v parentheses_gcc.vsh      (x86-64 Linux, with GNU as, objdump, gcc and timeout)
// Converted from parentheses_gcc.sh, which made the last six lines of output_parentheses.txt.
import os

const program = r'void f(long v){__asm__ volatile(".intel_syntax noprefix\n shr (%V[dx]), 32\n .att_syntax prefix\n":[dx]"+r"(v)::"cc");}
'
const rows = ['shr ebx, 5', 'shl foo bar, 5', 'rolb (rbx), 32', 'shl (rbx), 32', 'shl (ebx), 32']

// fail ends the run with exit 2 after a line on stderr.
@[noreturn]
fn fail(why string) {
	eprintln('parentheses_gcc: ${why}')
	exit(2)
}

// probe runs both parts in the current folder.
fn probe() ! {
	os.write_file('a.c', program)!
	built := os.exec(['timeout', '20', 'gcc', '-O2', '-c', 'a.c', '-o', 'a.o'])
	if built.exit_code == 0 {
		for line in os.exec(['objdump', '-d', 'a.o']).output.split_into_lines() {
			lower := line.to_lower()
			if lower.contains('shr') || lower.contains('shl') {
				println(line)
			}
		}
	} else {
		eprint(built.output)
	}
	for row in rows {
		os.write_file('x.s', '.intel_syntax noprefix\n${row}\n')!
		res := os.exec(['timeout', '10', 'as', '--32', 'x.s', '-o', 'x.o'])
		if res.exit_code == 0 {
			listing := os.exec(['objdump', '-d', 'x.o']).output.trim_right('\n')
			println('${row} => ${listing.all_after_last('\n').all_after_first('\t')}')
		} else {
			errors := res.output.split_into_lines().filter(it.contains('Error'))
			println('${row} => ${errors[0] or { '' }}')
		}
	}
}

for tool in ['timeout', 'as', 'objdump', 'gcc'] {
	os.find_abs_path_of_executable(tool) or { fail('${tool} is not on PATH') }
}
work := os.join_path(os.vtmp_dir(), 'parentheses_gcc_${os.getpid()}')
os.mkdir_all(work) or { fail('cannot make ${work}: ${err}') }
os.chdir(work) or { fail('cannot enter ${work}: ${err}') }
mut why := ''
probe() or { why = err.msg() }
os.chdir(os.dir(work)) or {}
os.rmdir_all(work) or { eprintln('parentheses_gcc: ${work} stays: ${err}') }
if why != '' {
	fail(why)
}
