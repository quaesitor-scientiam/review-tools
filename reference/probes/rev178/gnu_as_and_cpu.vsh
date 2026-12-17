// What GNU as and the CPU make of a shift with a prefix, a suffix or an octal count.
// trace: part 1 assembles each line alone with GNU as (Intel syntax) and prints objdump's reading;
//        part 2 builds a C program per line that sets CF, m=1 and rbx=1, runs the shift on m or
//        rbx, prints CF after and the values
// controls: part 1 `shl foo bar, 5` must fail; part 2 `shl dword ptr [rdi], 32` must keep CF=1 m=1,
//           `shl qword ptr [rdi], 32` must change m
// Usage: v gnu_as_and_cpu.vsh      (x86-64 Linux, with GNU as, objdump, gcc and timeout)
// Converted from gnu_as_and_cpu.sh, which made output_gnu_as_and_cpu.txt.
import os

const encode_rows = [
	'shl foo bar, 5',
	'rex.w shr dword ptr [rdi], 5',
	'REX.W shr dword ptr [rdi], 5',
	'rex.wrxb shr dword ptr [rdi], 5',
	'rex.b shr dword ptr [rdi], 5',
	'rex.w shr word ptr [rdi], 5',
	'rex.w shr byte ptr [rdi], 5',
	'rex.w shl ebx, 5',
	'rex.w shrl [rdi], 5',
	'rex.wb shl ebx, 5',
	'rex.rw shl ebx, 5',
	'rex64 shr dword ptr [rdi], 5',
	'rex.w shld [rdi], ebx, 5',
	'shr dword ptr [rdi], 032',
	'shr dword ptr [rdi], 040',
	'shr dword ptr [rdi], 08',
	'shr dword ptr [rdi], 00',
	'shr dword ptr [rdi], 0',
	'shll (rdi), 5',
	'shlq (edi), 5',
	'shl (rdi), 5',
	'shl (edi), 5',
]
const run_rows = [
	'shl dword ptr [rdi], 32',
	'shl qword ptr [rdi], 32',
	'rex.w shl dword ptr [rdi], 32',
	'rex.w shl word ptr [rdi], 32',
	'rex.w shl byte ptr [rdi], 32',
	'rex.w shl byte ptr [rdi], 64',
	'rex.w shl ebx, 32',
	'rex.w shl bl, 32',
	'rex.w rol byte ptr [rdi], 32',
	'rex.b shl dword ptr [rdi], 32',
	'shl dword ptr [rdi], 032',
	'shl dword ptr [rdi], 040',
	'shl dword ptr [rdi], 0100',
	'shl qword ptr [rdi], 0100',
	'shll (rdi), 32',
]
const program = r'#include <stdio.h>
int main(void){ unsigned long m=1,b=1; unsigned char c;
__asm__ volatile(".intel_syntax noprefix\n stc\n " INS "\n setc %0\n .att_syntax prefix\n":"=a"(c),"+b"(b):"D"(&m):"memory","cc");
printf("CF=%d m=%lx b=%lx\n",c,m,b); }
'

// fail ends the run with exit 2 after a line on stderr.
@[noreturn]
fn fail(why string) {
	eprintln('gnu_as_and_cpu: ${why}')
	exit(2)
}

// first_error returns the first line of `messages` that holds `Error`, or '' when none does.
fn first_error(messages string) string {
	for line in messages.split_into_lines() {
		if line.contains('Error') {
			return line
		}
	}
	return ''
}

// last_encoding returns the bytes and the text of the last instruction in x.o.
fn last_encoding() string {
	listing := os.exec(['objdump', '-d', 'x.o']).output.trim_right('\n')
	return listing.all_after_last('\n').all_after_first('\t')
}

// stdout_of_t runs ./t for at most 5 seconds and returns its stdout alone: a program the CPU stops
// prints nothing, and what `timeout` says about that on stderr is no result.
fn stdout_of_t() string {
	timeout := os.find_abs_path_of_executable('timeout') or { fail('timeout is not on PATH') }
	mut p := os.new_process(timeout)
	p.set_args(['5', './t'])
	p.set_redirect_stdio()
	p.run()
	out := p.stdout_slurp()
	p.wait()
	p.close()
	return out.trim_right('\n')
}

// probe runs both parts in the current folder.
fn probe() ! {
	for row in encode_rows {
		os.write_file('x.s', '.intel_syntax noprefix\n${row}\n')!
		res := os.exec(['timeout', '10', 'as', 'x.s', '-o', 'x.o'])
		if res.exit_code == 0 {
			println('as | ${row} => ${last_encoding()}')
		} else {
			println('as | ${row} => ERR ${first_error(res.output).all_after_last('Error: ')}')
		}
	}
	os.write_file('t.c', program)!
	for row in run_rows {
		res := os.exec(['timeout', '20', 'gcc', '-O0', '-DINS="${row}"', 't.c', '-o', 't'])
		if res.exit_code == 0 {
			println('run | ${row} => ${stdout_of_t()}')
		} else {
			println('run | ${row} => BUILD ${first_error(res.output)}')
		}
	}
	for line in os.read_lines('/proc/cpuinfo')! {
		if line.contains('model name') {
			println(line)
			break
		}
	}
}

for tool in ['timeout', 'as', 'objdump', 'gcc'] {
	os.find_abs_path_of_executable(tool) or { fail('${tool} is not on PATH') }
}
work := os.join_path(os.vtmp_dir(), 'gnu_as_and_cpu_${os.getpid()}')
os.mkdir_all(work) or { fail('cannot make ${work}: ${err}') }
os.chdir(work) or { fail('cannot enter ${work}: ${err}') }
mut why := ''
probe() or { why = err.msg() }
os.chdir(os.dir(work)) or {}
os.rmdir_all(work) or { eprintln('gnu_as_and_cpu: ${work} stays: ${err}') }
if why != '' {
	fail(why)
}
