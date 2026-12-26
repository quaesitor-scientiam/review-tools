#!/usr/bin/env -S v

// Cases for the graphify mode of detectors/detect_struct_wrapped_resource_leak.v. A small program
// stands in for `graphify`: it notes its arguments and prints the answer the case gives it, so
// the cases run where graphify is not installed (CI).
//
// The detector must ask about one declaration, `explain <path>:<line>` with the path relative to
// GRAPHIFY_REPO_ROOT, and use only an answer about that function in that file. Asked by bare
// name, graphify prints every declaration of that name, and the callers of all of them were
// scanned (found 2026-12-26 on `add_128`, which names a function and a method).
//
// Usage: v tests/leak_graph/run.vsh      (from anywhere; exits 1 when a case fails)
//
// trace: case exact_relative runs the detector in <work>/repo on `a.v`; make_holder's signature is
//   line 9 of a.v, so the stub must be run as `explain a.v:9 --graph <graph>`, and the answer's
//   caller b.v:4 binds the Holder to `_`, so the detector prints `b.v:4: DISCARDED` and exits 1.
// controls: exact_relative must report b.v and exit 1; other_function (the answer names another
//   function) must not scan b.v and must exit 0.
import os

const repo = os.real_path(os.join_path(@DIR, '..', '..'))
const exe_end = if os.user_os() == 'windows' { '.exe' } else { '' }

const stub_source = r"import os

fn main() {
	data := os.getenv('LEAK_DATA')
	os.write_file(data + '/graphify_ran', os.args[1..].join(' ')) or {}
	eprint(os.read_file(data + '/graphify_err') or { '' })
	print(os.read_file(data + '/graphify_out') or { '' })
	exit((os.read_file(data + '/graphify_code') or { '0' }).int())
}
"

// a.v: make_holder's signature is on line 9.
const a_v = 'module main

import crypto.ecdsa

struct Holder {
	key ecdsa.PrivateKey
}

fn make_holder() !(Holder, int) {
	k, _ := ecdsa.generate_key()!
	return Holder{
		key: k
	}, 1
}
'

// b.v calls a.v's make_holder on line 4 and drops the Holder.
const b_v = 'module main

fn discard_it() ! {
	_, n := make_holder()!
	println(n)
}
'

// c.v calls a make_holder of another module on line 4; it is no caller of a.v's.
const c_v = 'module other

fn drop_other() ! {
	_, m := make_holder()!
	println(m)
}
'

const ours = 'fn make_holder  (a.v:9)\nfn make_holder() !(Holder, int) { ... }   // a.v:9\ncalled by     : discard_it (b.v:3) at line 4\n'

struct Case {
	name     string
	answer   string // what the stub prints
	err      string // what the stub prints on stderr first, as graphify does its notes
	code     int    // the stub's exit code
	absolute bool   // pass a.v as an absolute path
	outside  bool   // GRAPHIFY_REPO_ROOT is a folder that does not hold a.v
	// GRAPHIFY_REPO_ROOT in upper case, Windows only: the folder is the same there.
	upper_root    bool
	trailing_root bool // GRAPHIFY_REPO_ROOT ends in a separator
	// GRAPHIFY_REPO_ROOT is the whole disk (`S:\` or `/`), so the paths in the selector and in
	// the answer are the case folder's path from the disk root plus `/a.v`, `/b.v`.
	disk_root bool
	rc        int // the detector's expected exit code
	ran       bool = true // the stub must have run, as `explain a.v:9 --graph <graph>`
	has       []string
	hasnt     []string
}

fn main() {
	work := os.join_path(os.vtmp_dir(), 'leak_graph_${os.getpid()}')
	os.rmdir_all(work) or {}
	os.mkdir_all(work)!
	defer {
		os.rmdir_all(work) or {}
	}
	vexe := @VEXE
	detector := os.join_path(work, 'detector${exe_end}')
	built := os.exec([vexe, '-o', detector, os.join_path(repo, 'detectors',
		'detect_struct_wrapped_resource_leak.v')])
	if built.exit_code != 0 {
		eprintln('cannot build the detector:\n${built.output}')
		exit(1)
	}
	stub_v := os.join_path(work, 'graphify_stub.v')
	os.write_file(stub_v, stub_source)!
	stub := os.join_path(work, 'graphify${exe_end}')
	sb := os.exec([vexe, '-o', stub, stub_v])
	if sb.exit_code != 0 {
		eprintln('cannot build the graphify stub:\n${sb.output}')
		exit(1)
	}
	root := os.join_path(work, 'repo')
	os.mkdir_all(root)!
	os.write_file(os.join_path(root, 'a.v'), a_v)!
	os.write_file(os.join_path(root, 'b.v'), b_v)!
	os.write_file(os.join_path(root, 'c.v'), c_v)!
	os.write_file(os.join_path(root, 'd.v'), b_v.replace('discard_it', 'keep_it'))!
	elsewhere := os.join_path(work, 'elsewhere')
	os.mkdir_all(elsewhere)!
	graph := os.join_path(work, 'graph.json')

	cases := [
		Case{
			name:   'exact_relative'
			answer: ours
			rc:     1
			has:    ['b.v:4: DISCARDED']
		},
		Case{
			name:     'exact_absolute'
			answer:   ours
			absolute: true
			rc:       1
			has:      ['b.v:4: DISCARDED']
		},
		Case{
			name:   'first_block_only'
			answer: ours +
				'\nfn make_holder  (other/x.v:2)\ncalled by     : drop_other (c.v:3) at line 4\n'
			rc:     1
			has:    ['b.v:4: DISCARDED']
			hasnt:  ['c.v']
		},
		Case{
			name:   'other_function'
			answer: 'fn other  (a.v:9)\ncalled by     : discard_it (b.v:3) at line 4\n'
			rc:     0
			has:    ['graphify: not used for make_holder']
			hasnt:  ['b.v']
		},
		Case{
			name:   'other_file'
			answer: 'fn make_holder  (z.v:9)\ncalled by     : discard_it (b.v:3) at line 4\n'
			rc:     0
			has:    ['graphify: not used for make_holder']
			hasnt:  ['b.v']
		},
		Case{
			name:   'no_callers'
			answer: 'fn make_holder  (a.v:9)\nfn make_holder() !(Holder, int) { ... }   // a.v:9\n'
			rc:     0
			has:    ['graphify: not used for make_holder', 'no `called by` line']
			hasnt:  ['b.v']
		},
		Case{
			name:   'graphify_fails'
			answer: 'no symbol matches: a.v:9\n'
			code:   1
			rc:     0
			has:    ['graphify: not used for make_holder', 'no symbol matches']
			hasnt:  ['b.v']
		},
		Case{
			name:       'root_in_upper_case'
			answer:     ours
			upper_root: true
			rc:         1
			has:        ['b.v:4: DISCARDED']
		},
		Case{
			name:   'note_before_answer'
			err:    'note: this graph may be out of date: it was extracted from 1111111111\n'
			answer: ours
			rc:     1
			has:    ['b.v:4: DISCARDED']
		},
		Case{
			name:   'note_before_failure'
			err:    'note: this graph may be out of date\nno symbol matches: a.v:9\n'
			answer: ''
			code:   1
			rc:     0
			has:    ['graphify: not used for make_holder', 'exited 1: no symbol matches']
			hasnt:  ['b.v', 'exited 1: note']
		},
		Case{
			name:   'blank_line_first'
			answer: '\n' + ours
			rc:     1
			has:    ['b.v:4: DISCARDED']
		},
		Case{
			name:   'blank_with_spaces_first'
			answer: '   \n' + ours
			rc:     1
			has:    ['b.v:4: DISCARDED']
		},
		Case{
			name:   'negative_exit'
			answer: ours
			code:   -1
			rc:     0
			has:    ['graphify: not used for make_holder']
			hasnt:  ['b.v']
		},
		Case{
			name:   'two_callers'
			answer: 'fn make_holder  (a.v:9)\ncalled by     : discard_it (b.v:3) at line 4, keep_it (d.v:3) at line 4\n'
			rc:     1
			has:    ['b.v:4: DISCARDED', 'd.v:4: DISCARDED', '2 caller file(s)']
		},
		Case{
			name:   'method_answer'
			answer: 'method make_holder  (a.v:9)\ncalled by     : discard_it (b.v:3) at line 4\n'
			rc:     1
			has:    ['b.v:4: DISCARDED']
		},
		Case{
			name:   'platform_tag'
			answer: 'fn make_holder  (a.v:9) [\$if windows]\ncalled by     : discard_it (b.v:3) at line 4\n'
			rc:     1
			has:    ['b.v:4: DISCARDED']
		},
		Case{
			name:   'other_line'
			answer: 'fn make_holder  (a.v:20)\ncalled by     : discard_it (b.v:3) at line 4\n'
			rc:     0
			has:    ['graphify: not used for make_holder']
			hasnt:  ['b.v']
		},
		Case{
			name:   'not_a_function'
			answer: 'struct make_holder  (a.v:9)\ncalled by     : discard_it (b.v:3) at line 4\n'
			rc:     0
			has:    ['graphify: not used for make_holder']
			hasnt:  ['b.v']
		},
		Case{
			name:          'root_trailing_slash'
			answer:        ours
			trailing_root: true
			rc:            1
			has:           ['b.v:4: DISCARDED']
		},
		Case{
			name:      'root_is_disk_root'
			answer:    ours
			disk_root: true
			rc:        1
			has:       ['b.v:4: DISCARDED']
		},
		Case{
			name:   'fails_with_answer'
			answer: ours
			code:   2
			rc:     0
			has:    ['graphify: not used for make_holder', 'exited 2']
			hasnt:  ['b.v']
		},
		Case{
			name:    'outside_root'
			answer:  ours
			outside: true
			rc:      0
			ran:     false
			has:     ['graphify: not used for make_holder', 'not inside GRAPHIFY_REPO_ROOT']
			hasnt:   ['b.v']
		},
	]
	mut failed := 0
	mut skipped := 0
	for c in cases {
		data := os.join_path(work, 'data_${c.name}')
		os.mkdir_all(data)!
		real_root := os.real_path(root).replace('\\', '/')
		disk := if os.user_os() == 'windows' { real_root[..3] } else { '/' }
		// from_disk is the case folder's path from the disk root, with a trailing `/`, or nothing.
		from_disk := if c.disk_root { real_root[disk.len..] + '/' } else { '' }
		answer := if c.disk_root {
			c.answer.replace('(a.v:', '(${from_disk}a.v:').replace('(b.v:', '(${from_disk}b.v:')
		} else {
			c.answer
		}
		os.write_file(os.join_path(data, 'graphify_out'), answer)!
		os.write_file(os.join_path(data, 'graphify_code'), c.code.str())!
		os.write_file(os.join_path(data, 'graphify_err'), c.err)!
		os.setenv('LEAK_DATA', data, true)
		os.setenv('GRAPHIFY_EXE', stub, true)
		os.setenv('GRAPHIFY_GRAPH', graph, true)
		if c.upper_root && os.user_os() != 'windows' {
			println('skip ${c.name}: Windows only')
			skipped++
			continue
		}
		given_root := if c.outside {
			elsewhere
		} else if c.upper_root {
			root.to_upper()
		} else if c.trailing_root {
			root + os.path_separator
		} else if c.disk_root {
			disk
		} else {
			root
		}
		os.setenv('GRAPHIFY_REPO_ROOT', given_root, true)
		os.chdir(root)!
		arg := if c.absolute { os.join_path(root, 'a.v') } else { 'a.v' }
		res := os.exec([detector, arg])
		ran_file := os.join_path(data, 'graphify_ran')
		ran := os.read_file(ran_file) or { '' }
		mut why := []string{}
		if res.exit_code != c.rc {
			why << 'exit ${res.exit_code}, want ${c.rc}'
		}
		want_ran := 'explain ${from_disk}a.v:9 --graph ${graph}'
		if c.ran && ran != want_ran {
			why << 'graphify ran as `${ran}`, want `${want_ran}`'
		}
		if !c.ran && os.exists(ran_file) {
			why << 'graphify ran as `${ran}`, want no run'
		}
		for h in c.has {
			if !res.output.contains(h) {
				why << 'output lacks `${h}`'
			}
		}
		for h in c.hasnt {
			if res.output.contains(h) {
				why << 'output holds `${h}`'
			}
		}
		if why.len == 0 {
			println('ok   ${c.name}')
		} else {
			failed++
			println('FAIL ${c.name}: ${why.join('; ')}\n${res.output}')
		}
	}
	os.chdir(repo)!
	for n in ['LEAK_DATA', 'GRAPHIFY_EXE', 'GRAPHIFY_GRAPH', 'GRAPHIFY_REPO_ROOT'] {
		os.unsetenv(n)
	}
	run := cases.len - skipped
	if failed > 0 {
		println('${failed} of ${run} cases failed (${skipped} skipped)')
		exit(1)
	}
	println('all ${run} cases passed (${skipped} skipped)')
}
