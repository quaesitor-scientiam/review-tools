// Builds each V program here with the C backend and with -native of two trees, runs what was built,
// and builds the C program with cc.
// trace: named_constants.v on head with -native:
//        `<head>/v -b native -o <work>/p named_constants.v`, then `<work>/p` prints the four
//        lines `literal: 258` to `spaced: ...`
// controls: `plain` must be false on every build; `named` must be 720 in the C backend and on
//           base's -native, and 208 on head's -native
// Usage: v run.vsh <base tree> <head tree> [later]
//   Both are V trees with a built ./v: vlang/v 53079381, and the same commit with
//   reviewed_head.patch applied. With `later`: c5e72cd7 and later_head.patch, and the programs
//   named later_*. Needs cc and timeout (Linux or macOS).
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

if os.args.len !in [3, 4] || (os.args.len == 4 && os.args[3] != 'later') {
	fail('usage: v run.vsh <base tree> <head tree> [later]')
}
later := os.args.len == 4
translated := if later { 'later_translated' } else { 'translated_constants' }
normal := if later { 'later_normal' } else { 'named_constants' }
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
work := os.join_path(os.vtmp_dir(), 'rev186_run_${os.getpid()}')
os.mkdir_all(work) or { fail('cannot make ${work}: ${err}') }
exe := os.join_path(work, 'p')
show('C, cc', built_output(['cc', '-O2'], os.join_path(@DIR, '${translated}.c'), exe))
for program in [translated, normal] {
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
