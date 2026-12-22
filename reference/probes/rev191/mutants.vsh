// Runs the change's test on copies of the head tree with a wrong compile-time condition, and
// shows the type of ts.tv_sec on targets the test does not list.
// trace: row `i386 || arm32` copies the tree, rewrites `$if x32 {` in the three files, and the
//   test passes, while `-arch rv32` reports `i64` there and `int` on head
// controls: the unchanged copy (`x32`) must pass; `i386` must fail, since arm32 then gets i64
// Usage: v mutants.vsh <head tree>    (vlang/v 6647b7b68f with a built ./v and thirdparty/tcc)
import os

const files = ['vlib/time/time_nix.c.v', 'vlib/os/sleeping.c.v', 'vlib/sync/timing_nix.c.v']

const test_file = 'vlib/v/tests/c_timespec_field_width_test.v'

const omitted = [['linux', 'rv32'], ['linux', 'wasm32'], ['linux', 'ppc'], ['freebsd', 'i386'],
	['macos', 'i386']]

const typ_source = 'module main

import time

fn main() {
	ts := C.timespec{}
	mut s := ""
	s = ts.tv_sec
	_ := time.second
}
'

// fail ends the run with exit 2 after a line on stderr.
@[noreturn]
fn fail(why string) {
	eprintln('mutants: ${why}')
	exit(2)
}

// type_on says which error `-check` gives for the assignment of the field to a string.
fn type_on(tree string, typ string, target []string) string {
	checked := os.exec(['timeout', '-k', '5', '200', os.join_path(tree, 'v'), '-os', target[0],
		'-arch', target[1], '-check', typ])
	for line in checked.output.split_into_lines() {
		if line.contains('error:') {
			return line.all_after('error:').trim_space()
		}
	}
	return 'no error, exit ${checked.exit_code}'
}

if os.args.len != 2 {
	fail('usage: v mutants.vsh <head tree>')
}
os.find_abs_path_of_executable('timeout') or { fail('timeout is not on PATH') }
head_tree := os.abs_path(os.args[1])
work := os.join_path(os.vtmp_dir(), 'rev191_mutants_${os.getpid()}')
os.mkdir_all(work) or { fail('cannot make ${work}: ${err}') }
typ := os.join_path(work, 'typ.v')
os.write_file(typ, typ_source) or { fail('cannot write ${typ}: ${err}') }
for index, cond in ['x32', 'i386', 'i386 || arm32', 'x32 && linux'] {
	tree := os.join_path(work, 'tree${index}')
	copied := os.exec(['cp', '-R', head_tree, tree])
	if copied.exit_code != 0 {
		fail('cannot copy the tree: ${copied.output}')
	}
	for file in files {
		path := os.join_path(tree, file)
		text := os.read_file(path) or { fail('cannot read ${path}: ${err}') }
		if !text.contains(r'$if x32 {') {
			fail('no condition to replace in ${path}')
		}
		os.write_file(path, text.replace(r'$if x32 {', r'$if ' + cond + ' {')) or {
			fail('cannot write ${path}: ${err}')
		}
	}
	ran := os.exec(['timeout', '-k', '10', '600', os.join_path(tree, 'v'), '-stats',
		os.join_path(tree, test_file)])
	println('condition `\$if ${cond}`: test exit ${ran.exit_code}')
	for line in ran.output.split_into_lines() {
		if line.contains('main.test_') {
			println('  ${line.trim_space().all_before(' ')} ${line.all_after('| ')}')
		}
	}
	for target in omitted {
		println('  ${target[0]} ${target[1]}: ${type_on(tree, typ, target)}')
	}
}
os.rmdir_all(work) or { eprintln('mutants: ${work} stays: ${err}') }
