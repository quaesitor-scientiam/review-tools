#!/usr/bin/env -S v

// Runs the rev 202 probes: each program is built with -b arm64 by each compiler and run.
// Usage: v run.vsh <dir with base/ head/ m4/ m5/ vlang trees, each with its built v> <this folder>
//   base = 30a5d4c8b0, head = 89f74d7ee3
//   m4 = head, builder.v: the zero value's module_name replaced by b.cur_module
//   m5 = head, native_struct_defaults.v: the plain field's element-wise build replaced by none
// trace: prog 'own_const', tree 'm4' -> m4/v -b arm64 -o <trees>/work/own_const_m4 own_const, then run it
//        and print "own_const m4: exit=0 :: <output>".
// controls: plain_field on head must print "5 5" (pass); a program that asserts false, built by
//           head, must exit 1 (fail); a build that fails does not count. The script exits 1 when either
//           row differs.
import os

const limit = '200'

fn run(vexe string, src string, exe string) string {
	b := os.exec(['timeout', '-k', '10', limit, vexe, '-b', 'arm64', '-o', exe, src])
	if b.exit_code != 0 {
		return 'BUILD FAILED: ${b.output.split_into_lines().filter(it.contains('error'))}'
	}
	r := os.exec(['timeout', '-k', '10', '20', exe])
	return 'exit=${r.exit_code} :: ${r.output.trim_space().replace('\n', ' | ')}'
}

fn test_run(tree string, name string, file string) string {
	r := os.exec(['timeout', '-k', '10', '400', os.join_path(tree, 'v'), 'test',
		os.join_path(tree, file)])
	return '${name} test ${file}: exit=${r.exit_code}'
}

fn main() {
	if os.args.len < 3 {
		eprintln('usage: v run.vsh <trees dir> <outputs folder>')
		exit(2)
	}
	trees := os.real_path(os.args[1])
	os.mkdir_all(os.args[2]) or { panic(err) }
	out := os.real_path(os.args[2])
	here := os.dir(@FILE)
	os.setenv('VFLAGS', '', true)
	work := os.join_path(trees, 'work')
	os.mkdir_all(work) or { panic(err) }
	fail := os.join_path(work, 'control_fail.v')
	os.write_file(fail, 'fn main() {\n\tassert false\n}\n') or { panic(err) }
	mut lines := ['control_fail head: ' +
		run(os.join_path(trees, 'head', 'v'), fail, os.join_path(work, 'control_fail'))]
	progs := ['caller_small', 'caller_large', 'alias_element', 'dotless_plain', 'dotless_generic',
		'defaults', 'own_const', 'plain_field']
	mut threads := []thread string{}
	for p in progs {
		for t in ['base', 'head', 'm4', 'm5'] {
			if t.starts_with('m') && p !in ['own_const', 'plain_field'] {
				continue
			}
			threads << spawn fn (trees string, work string, here string, p string, t string) string {
				return '${p} ${t}: ' + run(os.join_path(trees, t, 'v'), os.join_path(here, p),
					os.join_path(work, '${p}_${t}'))
			}(trees, work, here, p, t)
		}
	}
	lines << threads.wait()
	mut tests := []thread string{}
	for t in ['m4', 'm5'] {
		for f in ['vlib/v/ssa/native_sum_default_test.v', 'vlib/v/ssa/source_value_test.v',
			'vlib/v/tests/native_module_sum_composite_variant_test.v'] {
			tests << spawn test_run(os.join_path(trees, t), t, f)
		}
	}
	lines << tests.wait()
	// the test that was there before the change, under the default run and under the backend
	existing := 'vlib/v/tests/structs/native_fixed_array_field_defaults_test.v'
	for flags in [[]string{}, ['-b', 'arm64']] {
		mut args := ['timeout', '-k', '10', '400', os.join_path(trees, 'm5', 'v')]
		args << flags
		args << ['test', os.join_path(trees, 'm5', existing)]
		r := os.exec(args)
		lines << 'm5 test ${existing} [${flags.join(' ')}]: exit=${r.exit_code}'
	}
	os.write_lines(os.join_path(out, 'runs.txt'), lines) or { panic(err) }
	for l in lines {
		println(l)
	}
	if !lines[0].starts_with('control_fail head: exit=1 ') || 'plain_field head: exit=0 :: 5 5' !in lines {
		eprintln('a control row did not come out: this run does not count')
		exit(1)
	}
}
