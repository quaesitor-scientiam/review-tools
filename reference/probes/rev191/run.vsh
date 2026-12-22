// Builds each program here with base and with head on the C backend and runs what was built.
// trace: sum_arg.v -> base prints `int 5`, `end`; head prints only `end`
// controls: ctl_pass must print `int 5` on both; ctl_fail must fail to build on both
// Usage: v run.vsh <base tree> <head tree>
//   Both are vlang/v trees with a built ./v and thirdparty/tcc: 2ec7552397 and 6647b7b68f.
import os

// fail ends the run with exit 2 after a line on stderr.
@[noreturn]
fn fail(why string) {
	eprintln('run: ${why}')
	exit(2)
}

// verdict builds `src` with the compiler of `tree` and says how it went: `ok` with the exit code
// and output of the program, or `FAIL` with the first compiler line, warnings aside, with `error:`.
fn verdict(tree string, src string, exe string) string {
	built := os.exec(['timeout', '-k', '5', '200', os.join_path(tree, 'v'), '-b', 'c', '-o', exe,
		src])
	if built.exit_code != 0 {
		for line in built.output.split_into_lines() {
			if line.contains('error:') && !line.starts_with('warning:') {
				return 'FAIL${line.all_after('error:')}'
			}
		}
		return 'FAIL, exit ${built.exit_code}'
	}
	ran := os.exec(['timeout', '-k', '5', '10', exe])
	return 'ok, exit ${ran.exit_code}: ${ran.output.split_into_lines().join(' | ')}'
}

if os.args.len != 3 {
	fail('usage: v run.vsh <base tree> <head tree>')
}
os.find_abs_path_of_executable('timeout') or { fail('timeout is not on PATH') }
base_tree := os.abs_path(os.args[1])
head_tree := os.abs_path(os.args[2])
for tree in [base_tree, head_tree] {
	if !os.is_executable(os.join_path(tree, 'v')) {
		fail('no v in ${tree}')
	}
}
work := os.join_path(os.vtmp_dir(), 'rev191_run_${os.getpid()}')
os.mkdir_all(work) or { fail('cannot make ${work}: ${err}') }
for name in ['ctl_pass', 'ctl_fail', 'sum_arg', 'sum_ret', 'sum_append', 'sum_cast', 'dispatch',
	'arr', 'arr_var', 'mapa'] {
	src := os.join_path(@DIR, '${name}.v')
	println(name)
	println('  base: ${verdict(base_tree, src, os.join_path(work, '${name}_base'))}')
	println('  head: ${verdict(head_tree, src, os.join_path(work, '${name}_head'))}')
}
os.rmdir_all(work) or { eprintln('run: ${work} stays: ${err}') }
