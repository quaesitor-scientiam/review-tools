#!/usr/bin/env -S v run

// Rev 183: puts a time limit on the wait of `os.exec` on Windows and runs the new test
// `test_exec_waits_for_a_process_that_closed_its_output` against each limit.
// Usage, on Windows, with a vlang checkout that holds the test and a compiler `vnew.exe` built
// there: v run bounded_wait.vsh <checkout>
// trace: root = the checkout; file = root/vlib/os/os_windows.c.v; for the bound 100 the wait line
//   reads `C.WaitForSingleObject(proc_info.h_process, 100)`; the file is written back after the rows
// controls: C.INFINITE (the code as it is) must pass; 100, less than the child's sleep, must fail
import os

const wait_line = 'C.WaitForSingleObject(proc_info.h_process, C.INFINITE)'

fn main() {
	root := os.real_path(os.args[1] or { '.' })
	file := os.join_path(root, 'vlib', 'os', 'os_windows.c.v')
	original := os.read_file(file) or { panic(err) }
	if original.count(wait_line) != 1 {
		eprintln('the wait line is not in ${file} exactly once')
		exit(2)
	}
	vexe := os.join_path(root, 'vnew.exe')
	test := os.join_path(root, 'vlib', 'os', 'exec_helpers_test.v')
	defer {
		os.write_file(file, original) or { panic(err) }
	}
	for bound in ['C.INFINITE', '100', '1000'] {
		planted := original.replace(wait_line, 'C.WaitForSingleObject(proc_info.h_process, ${bound})')
		os.write_file(file, planted) or { panic(err) }
		res := os.exec([vexe, '-no-retry-compilation', 'test', test])
		mut seen := []string{}
		for line in res.output.split_into_lines() {
			l := line.trim_space()
			if l.contains('fn test_') || l.starts_with('Left value') {
				seen << l
			} else if l.starts_with('Summary for all') {
				seen << l.all_before('. Elapsed')
			}
		}
		println('wait=${bound} exit=${res.exit_code} ${seen.join(' | ')}')
	}
}
