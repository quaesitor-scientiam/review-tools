// Builds each V program here with the C backend and with -native of two trees, runs what was built,
// and builds the C program with cc.
// trace: signed_other_side.v on head with -native:
//        `<head>/v -b native -o <work>/p signed_other_side.v`, then `<work>/p` prints the four
//        lines `y zero: true` to `claim loop: 0`
// controls: `y zero` must be true and `small` 2 on every build; signed_other_side.v's `wrap` must
//           be true on base's -native and false on head's
// Usage: v run.vsh <base tree> <head tree>
//   Both are V trees with a built ./v: vlang/v a38dafecca (before PR 34195) and 29cba23bc8 (its
//   merge). Needs cc and timeout (Linux or macOS).
import os

// fail ends the run with exit 2 after a line on stderr.
@[noreturn]
fn fail(why string) {
	eprintln('run: ${why}')
	exit(2)
}

// built_output builds `src` with the command `build`, runs what was built with a limit, and returns
// its output, or `FAIL` and the first line of the build that holds `error`.
fn built_output(build []string, src string, exe string) string {
	if os.exists(exe) {
		os.rm(exe) or { fail('the last ${exe} stays: ${err}') }
	}
	mut args := ['timeout', '-k', '5', '120']
	args << build
	args << ['-o', exe, src]
	res := os.exec(args)
	if res.exit_code != 0 {
		errors := res.output.split_into_lines().filter(it.contains('error'))
		return 'FAIL ${errors[0] or { '' }}'
	}
	return os.exec(['timeout', '-k', '2', '10', exe]).output.trim_right('\n')
}

// show prints `out` under the heading `label`.
fn show(label string, out string) {
	println('--- ${label}')
	println(out)
}

if os.args.len != 3 {
	fail('usage: v run.vsh <base tree> <head tree>')
}
for tool in ['timeout', 'cc'] {
	os.find_abs_path_of_executable(tool) or { fail('${tool} is not on PATH') }
}
mut trees := map[string]string{}
for i, name in ['base', 'head'] {
	tree := os.abs_path(os.args[i + 1])
	if !os.is_executable(os.join_path(tree, 'v')) {
		fail('no built v in ${tree}')
	}
	trees[name] = tree
}
os.setenv('V_C_ERROR_BUG_REPORT_DISABLED', '1', true)
work := os.join_path(os.vtmp_dir(), 'rev182_run_${os.getpid()}')
os.mkdir_all(work) or { fail('cannot make ${work}: ${err}') }
exe := os.join_path(work, 'p')
show('C, cc', built_output(['cc', '-O2'], os.join_path(@DIR, 'signed_other_side.c'), exe))
for program in ['signed_other_side', 'translated_int'] {
	src := os.join_path(@DIR, '${program}.v')
	for name in ['base', 'head'] {
		tree := trees[name]
		v := os.join_path(tree, 'v')
		commit := os.exec(['git', '-C', tree, 'log', '-1', '--format=%h']).output.trim_space()
		os.chdir(tree) or { fail('cannot enter ${tree}: ${err}') }
		show('${program}, ${name} ${commit}, C backend', built_output([v], src, exe))
		show('${program}, ${name} ${commit}, -native', built_output([v, '-b', 'native'], src, exe))
	}
}
os.chdir(os.dir(work)) or {}
os.rmdir_all(work) or { eprintln('run: ${work} stays: ${err}') }
