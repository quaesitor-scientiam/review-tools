// Copies probes/ per break, applies one deliberate break to vprobe.v, runs the mutant tests and
// prints the first failing assertion, so each break names the test line that catches it.
// trace: break "none" -> find='' so the copy is unchanged; v test passes -> "none: PASS".
// trace: break "no-dollar-if" -> "'\$if ', 'for '" becomes "'for '"; the `$if a || b {` assertion fails.
// controls: "none" must PASS; "no-dollar-if" must FAIL at the `$if a || b` assertion.
// Usage: v breaks.vsh -Probes <review-tools>/probes -V <v.exe>
//   Any other argument, an option given twice or one with no value ends the script with exit 2,
//   and so does a -Probes folder that holds no vprobe.v.
// Converted from breaks.ps1, which made output_breaks_windows.txt.
import os

const options = ['-probes', '-v']
const usage = 'usage: v breaks.vsh -Probes <review-tools>/probes -V <v.exe>'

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
probes := opt('-Probes', '')
vexe := opt('-V', '')
if probes == '' || vexe == '' {
	eprintln(usage)
	exit(2)
}
need('-Probes', os.join_path(probes, 'vprobe.v'), false)
// Each break: its name, the text to find in vprobe.v, and the text that takes its place.
breaks := [
	['none', '', ''],
	['no-dollar-if', r"'\$if ', 'for '", "'for '"],
	['no-else-dollar-if', r"'} \$else \$if ', ", ''],
	['no-skip-after-return', r"for word in ['if ', '\$if '] {",
		r"for word in (if code.starts_with('return ') { []string{} } else { ['if ', '\$if '] }) {"],
	['inline-skip-plain-if-only', r"for word in ['if ', '\$if '] {", "for word in ['if '] {"],
]
for b in breaks {
	name, find, rep := b[0], b[1], b[2]
	folder := os.join_path(os.temp_dir(), 'rev171_break_${name}')
	if os.exists(folder) {
		os.rmdir_all(folder) or { panic(err) }
	}
	os.cp_all(probes, folder, true) or { panic(err) }
	f := os.join_path(folder, 'vprobe.v')
	mut text := os.read_file(f) or { panic(err) }
	if find != '' {
		if !text.contains(find) {
			println('${name}: FIND NOT IN FILE')
			continue
		}
		text = text.replace(find, rep)
		os.write_file(f, text) or { panic(err) }
	}
	code, out := run(vexe, ['test', os.join_path(folder, 'vprobe_mutants_test.v')])
	if code == 0 {
		println('${name}: PASS')
		continue
	}
	lines := out.split('\n')
	mut shown := ''
	for line in lines {
		if line.trim_space().to_lower().starts_with('> assert') {
			shown = line.trim_space()
			break
		}
	}
	if shown == '' {
		// No assertion line: the last three lines of the output. The .ps1 printed the same three
		// with their line ends left in, so its row ran over several lines.
		from := if lines.len > 3 { lines.len - 3 } else { 0 }
		shown = lines[from..].map(it.trim_right('\r')).join(' | ')
	}
	println('${name}: FAIL ${shown}')
}
