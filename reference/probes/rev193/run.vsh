#!/usr/bin/env -S v

// Runs the rev 193 probes against the vlang tree of the round, with that tree's own compiler.
// Usage: v run.vsh <vlang tree at fe3f8c73c9> <outputs folder>
// trace: tree = S:/repo/vlang/.claude/worktrees/key-wiping, so vexe = <tree>/vnew(.exe);
//        mode 'gcnone' -> flags ['-gc', 'none']; handles.v is built to <out>/h_gcnone(.exe) and run
//        once per row, e.g. row 'orig_after_copy' -> one line 'gcnone orig_after_copy: exit=0 :: went on: ...'.
// controls: handles row 'fresh' must print d3585cbf3c7f32f5420923e44950559d with exit 0 (pass);
//           handles row 'orig_after_orig' must exit non-zero with 'used after free' (fail).
import os

fn run_rows(vexe string, out string, src string, name string, flags []string, rows []string) []string {
	mut lines := []string{}
	exe := os.join_path(out, name + '.exe')
	cmd := '${os.quoted_path(vexe)} ${flags.join(' ')} -o ${os.quoted_path(exe)} ${os.quoted_path(src)}'
	b := os.execute(cmd)
	if b.exit_code != 0 {
		first := b.output.split_into_lines().filter(it.contains('error'))
		lines << '${name}: BUILD FAILED: ${first.join(' | ')}'
		return lines
	}
	for r in rows {
		res := os.execute('${os.quoted_path(exe)} ${r}')
		mut o := res.output.replace('\r', '').replace('\n', ' ').trim_space()
		if o.len > 120 {
			o = o[..120]
		}
		lines << '${name} ${r}: exit=${res.exit_code} :: ${o}'
	}
	return lines
}

fn main() {
	if os.args.len < 3 {
		eprintln('usage: v run.vsh <vlang tree> <outputs folder>')
		exit(2)
	}
	tree := os.real_path(os.args[1])
	out := os.real_path(os.args[2])
	vexe := os.join_path(tree, $if windows { 'vnew.exe' } $else { 'vnew' })
	here := os.dir(@FILE)
	os.setenv('V_C_ERROR_BUG_REPORT_DISABLED', '1', true)
	os.setenv('VFLAGS', '', true)
	mut lines := []string{}
	hrows := ['fresh', 'orig_after_orig', 'copy_after_orig', 'orig_after_copy', 'both', 'scoped_copy']
	modes := {
		'default':   []string{}
		'gcnone':    ['-gc', 'none']
		'autofree':  ['-autofree']
		'prealloc':  ['-prealloc', '-gc', 'none']
		'ownership': ['-ownership']
	}
	for m, f in modes {
		lines << run_rows(vexe, out, os.join_path(here, 'handles.v'), 'h_' + m, f, hrows)
	}
	for m, f in {
		'default':  []string{}
		'autofree': ['-autofree']
	} {
		lines << run_rows(vexe, out, os.join_path(here, 'af5.v'), 'af5_' + m, f, [
			'fresh',
			'ret',
		])
	}
	// the generated C of the -autofree build, to show the free the compiler inserts
	cfile := os.join_path(out, 'af5_autofree.c')
	os.execute('${os.quoted_path(vexe)} -autofree -o ${os.quoted_path(cfile)} ${os.quoted_path(os.join_path(here, 'af5.v'))}')
	for l in os.read_lines(cfile) or { [] } {
		if l.contains('aes__AesCipher__free(&') {
			lines << 'af5_autofree.c: ${l.trim_space()}'
		}
	}
	grows := ['nothing', 'control', 'encrypt', 'decrypt_bad', 'freeonly']
	lines << run_rows(vexe, out, os.join_path(here, 'gcmscan.v'), 'gcmscan', ['-gc', 'none', '-d',
		'track_heap'], grows)
	os.write_lines(os.join_path(out, 'runs.txt'), lines) or { panic(err) }
	for l in lines {
		println(l)
	}
}
