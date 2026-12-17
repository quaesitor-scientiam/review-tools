// Runs each program here with the old import on base and on head, and with the new import on head.
// trace: plain.v -> base "true", head old import "true", head new import "true"
// controls: plain must be ok in all three; interface_return must fail only with the old import on
//           head
// Usage: v run.vsh <base tree> <head tree>
//   Both are V trees with a built ./vnew: vlang/v ea73235600 and commit f4f35a9002 on it.
// Converted from run.sh, which made output_run.txt and took the trees from BASE and HEAD.
import os

// fail ends the run with exit 2 after a line on stderr.
@[noreturn]
fn fail(why string) {
	eprintln('run: ${why}')
	exit(2)
}

// verdict runs the program at `path` with ./vnew of `tree` and says how it went: `ok` when a line
// starts with `true`, with the first warning if there is one; else `FAIL` and the first line that
// holds `error:` or starts with `false`.
fn verdict(tree string, path string) string {
	os.chdir(tree) or { fail('cannot enter ${tree}: ${err}') }
	lines := os.exec(['timeout', '120', './vnew', 'run', path]).output.split_into_lines()
	if lines.any(it.starts_with('true')) {
		for line in lines {
			if line.contains('warning:') {
				return 'ok, warning:${line.all_after_last('warning:')}'
			}
		}
		return 'ok'
	}
	for line in lines {
		if line.contains('error:') {
			return 'FAIL error:${line.all_after_last('error:')}'
		}
		if line.starts_with('false') {
			return 'FAIL ${line}'
		}
	}
	return 'FAIL '
}

// with_new_import returns the text of a program that uses crypto.x25519 in place of the old module.
fn with_new_import(text string) string {
	return text.replace('x.crypto.curve25519', 'crypto.x25519').replace('curve25519.', 'x25519.')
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
os.setenv('V_C_ERROR_BUG_REPORT_DISABLED', '1', true)
work := os.join_path(os.vtmp_dir(), 'rev179_run_${os.getpid()}')
os.mkdir_all(work) or { fail('cannot make ${work}: ${err}') }
mut names := os.ls(@DIR) or { fail('cannot list ${@DIR}: ${err}') }
names.sort()
for name in names {
	if !name.ends_with('.v') {
		continue
	}
	old := os.join_path(@DIR, name)
	new := os.join_path(work, name)
	text := os.read_file(old) or { fail('cannot read ${old}: ${err}') }
	os.write_file(new, with_new_import(text)) or { fail('cannot write ${new}: ${err}') }
	println(name.all_before_last('.v'))
	println('  base, old import: ${verdict(base_tree, old)}')
	println('  head, old import: ${verdict(head_tree, old)}')
	println('  head, new import: ${verdict(head_tree, new)}')
}
os.chdir(os.dir(work)) or {}
os.rmdir_all(work) or { eprintln('run: ${work} stays: ${err}') }
