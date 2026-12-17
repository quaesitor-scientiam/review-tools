// Builds five programs of this folder with four compilers and prints what each build does.
// trace: each program here is built as a directory by the C backend (head) and by FastC of the
//        three trees; prints the output or the first error. ok.v under `C backend`: d/main.v is
//        built to out.bin, which prints 5, so the line is `  C backend: 5 `
// controls: ok.v prints 5 in all four; bad.v fails in all four
// Usage: v run.vsh <base tree> <head tree> <planted tree>      (each with a built ./vnew)
// Converted from run.sh, which made output_programs.txt. Needs timeout (Linux or macOS).
import os

const programs = ['ok', 'bad', 'header_one_line', 'header_wrapped', 'struct_argument']
const errors = ['undeclared type', 'undefined ident:', 'cannot convert', "'nope' undeclared"]

// fail ends the run with exit 2 after a line on stderr.
@[noreturn]
fn fail(why string) {
	eprintln('run: ${why}')
	exit(2)
}

// first_error returns what the first line of `log` with one of `errors` says from that text on,
// at most 60 characters, or '' when no line has one.
fn first_error(log string) string {
	for line in log.split_into_lines() {
		mut at := line.len
		for text in errors {
			at = int_min(at, line.index(text) or { line.len })
		}
		if at < line.len {
			return line[at..].limit(60)
		}
	}
	return ''
}

// one builds the folder d of the current folder with `compiler` and `options`, runs what came out
// and prints one line under `label`: the output on one line, or FAIL and the first error.
fn one(label string, compiler string, options []string) {
	if os.exists('out.bin') {
		os.rm('out.bin') or { fail('the last out.bin stays: ${err}') }
	}
	mut args := ['timeout', '-k', '5', '60', compiler]
	args << options
	args << ['-o', 'out.bin', 'd']
	built := os.exec(args)
	if built.exit_code == 0 {
		out := os.exec(['timeout', '-k', '2', '5', './out.bin']).output
		println('  ${label}: ${out.replace('\n', ' ')}')
	} else {
		println('  ${label}: FAIL ${first_error(built.output)}')
	}
}

if os.args.len != 4 {
	fail('usage: v run.vsh <base tree> <head tree> <planted tree>')
}
os.find_abs_path_of_executable('timeout') or { fail('timeout is not on PATH') }
mut compilers := []string{}
for tree in os.args[1..] {
	compiler := os.join_path(os.abs_path(tree), 'vnew')
	if !os.is_executable(compiler) {
		fail('no vnew in ${tree}')
	}
	compilers << compiler
}
os.unsetenv('VFLAGS')
os.unsetenv('VEXE')
work := os.join_path(os.vtmp_dir(), 'rev174_run_${os.getpid()}')
os.mkdir_all(os.join_path(work, 'd')) or { fail('cannot make ${work}: ${err}') }
os.chdir(work) or { fail('cannot enter ${work}: ${err}') }
fastc := ['-b', 'fastc', '-gc', 'none']
for program in programs {
	println('${program}.v')
	os.cp(os.join_path(@DIR, '${program}.v'), os.join_path('d', 'main.v')) or {
		fail('cannot copy ${program}.v: ${err}')
	}
	one('C backend', compilers[1], [])
	one('base', compilers[0], fastc)
	one('head', compilers[1], fastc)
	one('head, pending struct local cleared at a generic call', compilers[2], fastc)
}
os.chdir(os.dir(work)) or {}
os.rmdir_all(work) or { eprintln('run: ${work} stays: ${err}') }
