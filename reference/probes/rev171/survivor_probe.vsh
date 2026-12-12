// survivor_probe: for the unmutated vprobe.v and each surviving mutant, print what
// clause_drops and top_clause_drops return for a set of lines, and diff each mutant's
// output with the unmutated one.
// trace: for mutant m11, edits = {1751: 'if true {'}; line 1751 of the target at
//   <folder>/probes/vprobe.v ('	if !lead {') becomes '	if true {'; the probe test writes to
//   PROBE_OUT = <folder>/out.txt; out['m11'] holds that file's text.
// controls: base vs base-rerun must be identical (must pass); m11 must differ on the line
//   "	|| s == 'a = b' && t" (must fail), since s then moves to inside the string.
// Usage: v survivor_probe.vsh [-only m11,m6] [-V <v.exe>] [-Root <review-tools tree>] [-Sp <folder>]
//   Without an option, its path is the one of the run that made output_survivors_windows.txt.
//   Any other argument, an option given twice or one with no value ends the script with exit 2,
//   and so does a -Root that holds no probes/vprobe.v.
// Converted from survivor_probe.ps1, which made that output.
import os

const options = ['-only', '-v', '-root', '-sp']
const usage = 'usage: v survivor_probe.vsh [-only m11,m6] [-V <v.exe>] [-Root <review-tools tree>] [-Sp <folder>]'

// The test that is put beside each target of vprobe.v. A double quote of it is written @DQ@ here.
const probe_test = r"module main

import os

const probe_lines = ['', '   ', '	// c', '	|| a', @DQ@	|| s == 'a = b' && t@DQ@, '	&& c || d',
	'	if  && b {', '	if a ||  b {', '	x := if a || b { 1 } else { 2 }', '	} else if a && b {',
	'	\$if a || b {', '	} \$else \$if a && b {', '	return a || b', '	return \$if a || b { 1 } \$else { 2 }',
	'	assert a && b, @DQ@m@DQ@', '	for a && b {', '	x = a || b', @DQ@	if s == ' = ' || t {@DQ@,
	@DQ@	x := f(a || b) && c@DQ@, '	if a && (b || c) {']

fn test_probe() {
	mut out := []string{}
	for l in probe_lines {
		d, s, e := top_clause_drops(l)
		out << '[${l}] =>${clause_drops(l)} | top ${d} ${s} ${e}'
	}
	os.write_file(os.getenv('PROBE_OUT'), out.join('\n') + '\n')!
}".replace('@DQ@', '"')

// Mutant is one target of vprobe.v: its name, and the new text of each line it changes.
struct Mutant {
	name  string
	edits map[int]string
}

// check_args ends the script with a reason, the usage line and exit 2 unless the command line
// is a row of pairs: an option of `options`, in any case and given once, and after it a value
// that is not itself such an option.
fn check_args() {
	args := os.args[1..]
	mut seen := []string{}
	mut i := 0
	for i < args.len {
		name := args[i].to_lower()
		mut reason := ''
		if name !in options {
			reason = 'unknown argument: ${args[i]}'
		} else if name in seen {
			reason = '${args[i]} is given twice'
		} else if i + 1 >= args.len || args[i + 1].to_lower() in options {
			reason = '${args[i]} needs a value'
		}
		if reason != '' {
			eprintln(reason)
			eprintln(usage)
			exit(2)
		}
		seen << name
		i += 2
	}
}

// opt returns the value that follows the option `name` on the command line, or `fallback` when
// the option is not given. The name is matched without regard to case. check_args has run by
// then, so an option that is given has its value.
fn opt(name string, fallback string) string {
	for i, arg in os.args {
		if arg.to_lower() == name.to_lower() && i + 1 < os.args.len {
			return os.args[i + 1]
		}
	}
	return fallback
}

// need ends the script with a line that names `path` and exit 2 unless `path` is there: a
// folder when `folder` is true, a file when not. `what` is the option the path came from.
fn need(what string, path string, folder bool) {
	if (folder && os.is_dir(path)) || (!folder && os.is_file(path)) {
		return
	}
	kind := if folder { 'folder' } else { 'file' }
	eprintln('${what}: no such ${kind}: ${path}')
	exit(2)
}

// run starts the program at `exe` with `args` and returns its exit code and its output: stdout
// and stderr together, in the order written.
fn run(exe string, args []string) (int, string) {
	mut parts := [exe]
	parts << args
	res := os.exec(parts)
	return res.exit_code, res.output
}

check_args()
only := opt('-only', '').to_lower().split(',').filter(it != '')
vexe := opt('-V', 'S:\\repo\\vlang-wt\\os-survivor-tests\\v.exe')
os.setenv('V_C_ERROR_BUG_REPORT_DISABLED', '1', true)
root := opt('-Root', 'S:\\repo\\review-tools\\.claude\\worktrees\\vprobe-comptime-clause-drop-ea4049')
sp := opt('-Sp', 'S:\\temp\\claude\\s\\745065725837\\scratchpad\\survivors')
need('-Root', os.join_path(root, 'probes', 'vprobe.v'), false)
mutants := [
	Mutant{'base', {}},
	Mutant{'base2', {}},
	Mutant{'m11', {
		1751: '\tif true {'
	}},
	Mutant{'m6', {
		1745: "\tif code.starts_with('//') {"
	}},
	Mutant{'m14', {
		1752: '\t\t' +
			r"for word in ['} else if ', '} \$else \$if ', 'return ', 'if ', '\$if ', 'for ', 'assert '].reverse() {"
	}},
	Mutant{'m19', {
		1767: '\t\t' + r"for word in ['if ', '\$if '].reverse() {"
	}},
	Mutant{'m30', {
		1798: "\t\t} else if depth == 0 && i + 4 <= e && line[i..i + 4] in [' && ', ' || '] {"
	}},
]
mut out := map[string]string{}
for m in mutants {
	if only.len > 0 && m.name.to_lower() !in only && m.name != 'base' {
		continue
	}
	folder := os.join_path(sp, m.name)
	if os.exists(folder) {
		os.rmdir_all(folder) or { panic(err) }
	}
	os.mkdir_all(os.join_path(folder, 'probes')) or { panic(err) }
	target := os.join_path(folder, 'probes', 'vprobe.v')
	os.cp(os.join_path(root, 'probes', 'vprobe.v'), target) or { panic(err) }
	whole := os.read_file(target) or { panic(err) }
	mut lines := whole.split('\n')
	count := if whole.ends_with('\n') { lines.len - 1 } else { lines.len }
	past := m.edits.keys().filter(it > count)
	if past.len > 0 {
		// The .ps1 showed a PowerShell error here.
		println('${m.name}: line ${past[0]} is past the end of vprobe.v (${count} lines), skipped')
		continue
	}
	for ln, text in m.edits {
		old := lines[ln - 1]
		lines[ln - 1] = text
		println('${m.name} line ${ln}: [${old}] -> [${lines[ln - 1]}]')
	}
	os.write_file(target, lines.join('\n')) or { panic(err) }
	test := os.join_path(folder, 'probes', 'zz_probe_test.v')
	os.write_file(test, probe_test) or { panic(err) }
	probe_out := os.join_path(folder, 'out.txt')
	os.setenv('PROBE_OUT', probe_out, true)
	code, shown := run(vexe, ['test', test])
	if code != 0 {
		println('${m.name}: v test exit ${code}')
		tail := shown.split_into_lines()
		from := if tail.len > 15 { tail.len - 15 } else { 0 }
		for line in tail[from..] {
			println(line)
		}
		continue
	}
	out[m.name] = os.read_file(probe_out) or { panic(err) }
}
println('--- base output')
if 'base' in out {
	println(out['base'])
}
for name, text in out {
	if name == 'base' {
		continue
	}
	a := out['base'].split('\n')
	b := text.split('\n')
	mut diff := []string{}
	for i in 0 .. a.len {
		other := if i < b.len { b[i] } else { '' }
		// As in the .ps1, two lines that differ only in the case of letters count as the same.
		if i >= b.len || a[i].to_lower() != other.to_lower() {
			diff << '  base: ${a[i]}'
			diff << '  ${name}: ${other}'
		}
	}
	if diff.len > 0 {
		println('--- ${name}: DIFFERS')
		for line in diff {
			println(line)
		}
	} else {
		println('--- ${name}: identical')
	}
}
