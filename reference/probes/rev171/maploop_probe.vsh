// maploop_probe: does vprobe mutate report a generated loop cut of a map loop as NOT APPLICABLE
// (and not INVALID), while the same cut of an array loop runs?
// trace: tree = <scratchpad>/maploop_tree holds maploop.v (fn total over map[string]int, fn
//   total_arr over []int) and maploop_test.v; the spec's functions are total and total_arr;
//   vprobe writes its table to stdout, captured in `text`.
// controls: total_arr's `#[..1]` cut must be KILLED (must run); total's `#[..1]` cut must be
//   NOT APPLICABLE (the claim). If the first is not KILLED, the probe is wrong.
// Usage: v maploop_probe.vsh [-Sp <scratch folder>] [-V <v.exe>] [-Vprobe <vprobe.exe>]
//   Without an option, its path is the one of the run that made output_maploop_windows.txt.
//   Any other argument, an option given twice or one with no value ends the script with exit 2.
// Converted from maploop_probe.ps1, which made that output.
import os

const options = ['-sp', '-v', '-vprobe']
const usage = 'usage: v maploop_probe.vsh [-Sp <scratch folder>] [-V <v.exe>] [-Vprobe <vprobe.exe>]'

const maploop_v = "module main

fn total(m map[string]int) int {
	mut t := 0
	for _, x in m {
		t += x
	}
	return t
}

fn total_arr(a []int) int {
	mut t := 0
	for x in a {
		t += x
	}
	return t
}

fn main() {
	println(total({
		'a': 1
	}) + total_arr([1]))
}"
const maploop_test_v = "module main

fn test_total() {
	assert total({
		'a': 1
		'b': 2
	}) == 3
}

fn test_total_arr() {
	assert total_arr([1, 2]) == 3
}"

// Spec is the spec file of `vprobe mutate`.
struct Spec {
	test         string
	build        string
	tree         string
	work         string
	jobs         int
	source       string
	changed_from string
	functions    []string
}

// quoted returns `s` as a JSON string. It escapes the backslash and the double quote, which are
// the two characters of that kind a path or a command line here can hold.
fn quoted(s string) string {
	return '"' + s.replace('\\', '\\\\').replace('"', '\\"') + '"'
}

// json returns the spec as the text of a JSON object.
fn (s Spec) json() string {
	return '{"test": ${quoted(s.test)}, "build": ${quoted(s.build)}, "tree": ${quoted(s.tree)}, ' +
		'"work": ${quoted(s.work)}, "jobs": ${s.jobs}, "source": ${quoted(s.source)}, ' +
		'"changed_from": ${quoted(s.changed_from)}, "functions": [${s.functions.map(quoted(it)).join(', ')}]}'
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

// run starts the program at `exe` with `args` and returns its exit code and its output: stdout
// and stderr together, in the order written.
fn run(exe string, args []string) (int, string) {
	mut parts := [exe]
	parts << args
	res := os.exec(parts)
	return res.exit_code, res.output
}

check_args()
os.setenv('V_C_ERROR_BUG_REPORT_DISABLED', '1', true)
// The folder is made absolute, and so is a compiler that is given with a folder: vprobe runs the
// commands of the spec from other folders. Both get `/`, as in the recorded run.
sp := os.abs_path(opt('-Sp', 'S:/temp/claude/s/745065725837/scratchpad')).replace('\\',
	'/')
mut vexe := opt('-V', 'S:/repo/vlang-wt/os-survivor-tests/v.exe')
if vexe.contains('/') || vexe.contains('\\') {
	vexe = os.abs_path(vexe).replace('\\', '/')
}
vprobe := opt('-Vprobe', '${sp}/vprobe.exe')
tree := '${sp}/maploop_tree'
work := '${sp}/maploop_work'
for folder in [tree, work] {
	if os.exists(folder) {
		os.rmdir_all(folder) or { panic(err) }
	}
}
os.mkdir_all(tree) or { panic(err) }
os.write_file('${tree}/maploop.v', maploop_v) or { panic(err) }
os.write_file('${tree}/maploop_test.v', maploop_test_v) or { panic(err) }
// The spec holds command lines, so a compiler path is put in double quotes unless it holds only
// ASCII letters, digits and `_ . / : -`, as the path of the recorded run does.
plain := vexe.bytes().all(it.is_alnum() || it in [`_`, `.`, `/`, `:`, `-`])
cmd := if plain { vexe } else { '"${vexe}"' }
spec := Spec{
	test:         '${cmd} test .'
	build:        '${cmd} -check .'
	tree:         tree
	work:         work
	jobs:         2
	source:       '${tree}/maploop.v'
	changed_from: '${sp}/maploop_empty.v'
	functions:    ['total', 'total_arr']
}
os.write_file('${sp}/maploop_empty.v', '') or { panic(err) }
os.write_file('${sp}/maploop_spec.json', spec.json()) or { panic(err) }
code, text := run(vprobe, ['mutate', '${sp}/maploop_spec.json'])
// The lines the .ps1 kept, matched as it did, without regard to case.
mut kept := 0
for line in text.split_into_lines() {
	lower := line.to_lower()
	if line.starts_with('#') || lower.contains('loop sees') || lower.contains('survived')
		|| lower.contains('not applicable') || lower.contains('invalid') {
		println(line)
		kept++
	}
}
if kept == 0 && text.trim_space() != '' {
	// No such line, as when vprobe cannot be started: all that was written.
	println(text.trim_space())
}
println('vprobe exit=${code}')
