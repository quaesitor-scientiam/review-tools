// detect_nested_vexe_env — flags a `_test.v` file that starts the compiler again
// (`@VEXE`, or a name bound to `@VEXE`, `os.quoted_path(@VEXE)` or
// `os.getenv('VEXE')`) and never clears `VFLAGS`, while another `_test.v` file in
// the same folder does clear it. The child then takes the flags of the process that
// runs the test. vlang's `v test`, `v test-self` and `v test-all` unset `VFLAGS`
// first, so this happens when the file is run directly (`./v file_test.v`): then
// `-cc gcc` or `-gc none` reaches the child, and the test can fail with the code
// right, or pass with it wrong (vreview Angle J, rev 149).
//
// Missed on vlang commit 6469f6f4d0 (adversarial round of 2026-11-28, 3 of 3
// refuters): `vlib/v/gen/fastc/pthread_typedef_test.v` built its program with a
// plain `cmdexec.run(@VEXE, ...)`. Run directly under `VFLAGS='-cc gcc'` it failed
// with the fix in place, and under `VFLAGS='-gc none'` it passed without the fix,
// because the Boehm file holding the fix is then not compiled. 108 of the folder's tests clear
// VFLAGS (`os.unsetenv('VFLAGS')`, or `'VFLAGS': ''` in the environment map they
// pass), and say why.
//
// Starting the compiler, as spelled in vlang's tests (git grep, 2026-11-28; `os.exec`, 2026-12-15):
// `cmdexec.run`, `cmdexec.run_in`, `cmdexec.run_in_merged_with_env`,
// `cmdexec.run_with_timeout`, `cmdexec.display`, `os.new_process`, `os.exec`, `os.execute`
// (and its `_opt`, `_or_exit`, `_or_panic` forms), `os.system` and `os.system_args`,
// with `@VEXE` or a bound name on the same line. Clearing: `os.unsetenv('VFLAGS')`,
// `os.setenv('VFLAGS', ...)`, or a `'VFLAGS': ...` entry, in either quote style. A
// value set on purpose (`os.setenv('VFLAGS', '-b js', true)` in cmd/tools/vfmt_test.v)
// counts too: the child then gets the test's flags, not the outer ones.
// The non-test `.v` files of the folder are read as part of the target, since a
// test is compiled with them.
//
// This is an enumerate-and-verify aid: a flag is a candidate, not a bug. A test
// that wants the outer flags on purpose says so in a comment, and its row says why.
//
// Usage: detect_nested_vexe_env <file> [base_copy_or_empty]
//   The second argument is accepted and never scanned.
// Exit: 1 = the target starts the compiler, clears nothing, and a sibling clears;
//   0 = otherwise, or not a `_test.v` file; 2 = usage error or an unreadable target.
module main

import os

const start_calls = ['cmdexec.run(', 'cmdexec.run_in(', 'cmdexec.run_in_merged_with_env(',
	'cmdexec.run_with_timeout(', 'cmdexec.display(', 'os.new_process(', 'os.exec(', 'os.execute(',
	'os.execute_opt(', 'os.execute_or_exit(', 'os.execute_or_panic(', 'os.system(', 'os.system_args(']

const vexe_sources = ['@VEXE', "os.getenv('VEXE')", 'os.getenv("VEXE")']

fn main() {
	if os.args.len < 2 {
		eprintln('usage: detect_nested_vexe_env <file> [base_copy_or_empty]')
		exit(2)
	}
	file := os.args[1]
	if !file.ends_with('_test.v') {
		println('=== nested compiler environment detector: ${file} (not a _test.v file, skipping) ===')
		exit(0)
	}
	println('=== nested compiler environment detector: ${file} ===')
	target := os.read_file(file) or {
		eprintln('cannot read ${file}')
		exit(2)
	}
	folder := os.dir(file)
	mut own := target
	mut siblings := []string{}
	names := os.ls(if folder == '' { '.' } else { folder }) or { []string{} }
	for name in names {
		path := os.join_path(folder, name)
		if !name.ends_with('.v') || os.real_path(path) == os.real_path(file) || os.is_dir(path) {
			continue
		}
		if name.ends_with('_test.v') {
			siblings << path
		} else {
			// a test is compiled with the module's other files
			own += '\n' + os.read_file(path) or { '' }
		}
	}
	start_line := first_compiler_start(target)
	if start_line == 0 {
		println('RESULT: the test does not start the compiler.')
		exit(0)
	}
	if spelling := clear_spelling(own) {
		println('RESULT: the test clears or sets VFLAGS (`${spelling}`).')
		exit(0)
	}
	siblings.sort()
	for sibling in siblings {
		text := os.read_file(sibling) or { continue }
		if spelling := clear_spelling(text) {
			println("  line ${start_line}: starts the compiler and never clears VFLAGS; the child takes the outer run's flags")
			println('  sibling ${sibling} clears it: `${spelling}`')
			println('  `v test`, `v test-self` and `v test-all` unset VFLAGS before a test starts, so a run through them cannot show this')
			println('RESULT: 1 test starts the compiler with the outer VFLAGS while a sibling clears them; clear them as the sibling does, or run its known-pass and known-fail rows DIRECTLY (`VFLAGS=<set> v file_test.v`) under each CI flag set (Angle J, rev 149).')
			exit(1)
		}
	}
	println('RESULT: the test starts the compiler without clearing VFLAGS, and no sibling in the folder clears it.')
	exit(0)
}

// first_compiler_start returns the 1-based line of the first call that starts the
// compiler (a start call with `@VEXE` or a bound name on the same line), or 0.
fn first_compiler_start(text string) int {
	lines := text.split_into_lines()
	mut bound := []string{}
	for line in lines {
		trimmed := line.trim_space()
		// Only a name whose whole value is the compiler's path is bound:
		// `r := cmdexec.run(@VEXE, ...)` binds nothing.
		mut name := ''
		mut value := ''
		if trimmed.starts_with('const ') && trimmed.contains('=') {
			name = trimmed.all_after('const ').all_before('=').trim_space()
			value = trimmed.all_after('=')
		} else if trimmed.contains(':=') {
			name = trimmed.all_before(':=').trim_space().all_after('mut ').trim_space()
			value = trimmed.all_after(':=')
		}
		value = value.replace(' ', '')
		for source in vexe_sources {
			if value in [source, 'os.quoted_path(${source})', 'os.real_path(${source})']
				&& is_ident(name) && name !in bound {
				bound << name
			}
		}
	}
	for i, line in lines {
		if line.trim_space().starts_with('//') {
			continue
		}
		if !start_calls.any(line.contains(it)) {
			continue
		}
		if vexe_sources.any(line.contains(it)) {
			return i + 1
		}
		for name in bound {
			if contains_word(line, name) {
				return i + 1
			}
		}
	}
	return 0
}

// clear_spelling returns the first line in `text` that clears or sets VFLAGS, or none.
// Each line is compared with its spaces and tabs removed and `"` read as `'`.
fn clear_spelling(text string) ?string {
	forms := ["os.unsetenv('VFLAGS')", "os.setenv('VFLAGS',", "'VFLAGS':"]
	for line in text.split_into_lines() {
		trimmed := line.trim_space()
		if trimmed.starts_with('//') {
			continue
		}
		flat := trimmed.replace(' ', '').replace('\t', '').replace('"', "'")
		for form in forms {
			if flat.contains(form) {
				return trimmed
			}
		}
	}
	return none
}

fn is_ident(s string) bool {
	if s.len == 0 || !(s[0].is_letter() || s[0] == `_`) {
		return false
	}
	return s.bytes().all(it.is_letter() || it.is_digit() || it == `_`)
}

// contains_word reports whether `name` occurs in `line` with no identifier
// character on either side.
fn contains_word(line string, name string) bool {
	mut from := 0
	for {
		idx := line.index_after(name, from) or { return false }
		before_ok := idx == 0 || !is_ident_byte(line[idx - 1])
		after := idx + name.len
		after_ok := after >= line.len || !is_ident_byte(line[after])
		if before_ok && after_ok {
			return true
		}
		from = idx + 1
	}
	return false
}

fn is_ident_byte(c u8) bool {
	return c.is_letter() || c.is_digit() || c == `_`
}
