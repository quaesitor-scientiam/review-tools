// Builds each program here with FastC of base and of head and with head's stock C backend, and runs
// what was built.
// trace: plain.v -> base, head and stock each give `ok, exit 0: 0 2 0 end`
// controls: plain must be ok in all three; refused must fail in all three
// Usage: v run.vsh <base tree> <head tree>
//   Both are V trees with a built ./vnew: vlang/v 575d7159e3, and the same with the reviewed change.
import os

// fail ends the run with exit 2 after a line on stderr.
@[noreturn]
fn fail(why string) {
	eprintln('run: ${why}')
	exit(2)
}

// verdict builds the folder `src` with the compiler of `tree` and says how it went: `ok` with the
// exit code and output of the program, or `FAIL` with what follows `error:` in the first line of the
// compiler that holds it.
fn verdict(tree string, flags []string, src string, exe string) string {
	vnew := os.join_path(tree, 'vnew')
	mut args := ['timeout', '-k', '5', '60', vnew]
	args << flags
	args << ['-nocache', '-gc', 'none', '-o', exe, src]
	built := os.exec(args)
	if built.exit_code != 0 {
		for line in built.output.split_into_lines() {
			if line.contains('error:') {
				return 'FAIL${line.all_after('error:')}'
			}
		}
		return 'FAIL'
	}
	ran := os.exec(['timeout', '-k', '5', '10', exe])
	return 'ok, exit ${ran.exit_code}: ${ran.output.split_into_lines().join(' ')}'
}

if os.args.len != 3 {
	fail('usage: v run.vsh <base tree> <head tree>')
}
os.find_abs_path_of_executable('timeout') or { fail('timeout is not on PATH') }
base_tree := os.abs_path(os.args[1])
head_tree := os.abs_path(os.args[2])
for tree in [base_tree, head_tree] {
	if !os.is_executable(os.join_path(tree, 'vnew')) {
		fail('no vnew in ${tree}')
	}
}
os.setenv('V_MACOS_V3_NO_FALLBACK', '1', true)
os.setenv('V_C_ERROR_BUG_REPORT_DISABLED', '1', true)
work := os.join_path(os.vtmp_dir(), 'rev181_run_${os.getpid()}')
mut names := os.ls(@DIR) or { fail('cannot list ${@DIR}: ${err}') }
names.sort()
for file in names {
	if !file.ends_with('.v') {
		continue
	}
	name := file.all_before_last('.v')
	src := os.join_path(work, name)
	os.mkdir_all(src) or { fail('cannot make ${src}: ${err}') }
	text := os.read_file(os.join_path(@DIR, file)) or { fail('cannot read ${file}: ${err}') }
	os.write_file(os.join_path(src, 'main.v'), text) or { fail('cannot write main.v: ${err}') }
	exe := os.join_path(work, '${name}.out')
	println(name)
	println('  base:  ${verdict(base_tree, ['-b', 'fastc'], src, exe)}')
	println('  head:  ${verdict(head_tree, ['-b', 'fastc'], src, exe)}')
	println('  stock: ${verdict(head_tree, [], src, exe)}')
}
os.rmdir_all(work) or { eprintln('run: ${work} stays: ${err}') }
