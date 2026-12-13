// Applies one clause drop at a time to a copy of a V file and runs `v -check` on the copy, printing
// OK or the first error line. Rows: the drops vprobe made before rev 171 (keyword taken) and after.
// Usage: v compile_drops.vsh -Vlang <vlang checkout> -Review <review-tools checkout> -V <v.exe>
//   Any other argument, an option given twice or one with no value ends the script with exit 2,
//   and so does a checkout that lacks the file the rows change.
// trace: row "file.c.v:112 old first" -> line 112 "	$if freestanding || syscalls {" loses
//   "$if freestanding || " -> "	syscalls {" -> v -check prints an error.
// controls: row "control: unchanged" must print OK; row "file.c.v:112 old first" must print an error.
// Converted from compile_drops.ps1, which made output_compile_drops_windows.txt.
import os

// The text of the exit line of cmd_mutate, by which that line is found.
const exit_line = 'return if survived > 0 || untested > 0 || unstable_count > 0'
const options = ['-vlang', '-review', '-v']
const usage = 'usage: v compile_drops.vsh -Vlang <vlang checkout> -Review <review-tools checkout> -V <v.exe>'

// Row is one drop: its name, the file, the line (0: the exit line of cmd_mutate, found by its
// text, so the row survives line moves), the text to find on that line, and the text that takes
// its place.
struct Row {
	name string
	src  string
	line int
	find string
	rep  string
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

// digits_end returns the index after the run of digits that starts at `at` in `s`; it is `at`
// when no digit stands there.
fn digits_end(s string, at int) int {
	mut i := at
	for i < s.len && s[i].is_digit() {
		i++
	}
	return i
}

// from_position returns `line` from the first `<digits>:<digits>: error:` in it, the word
// `error` in any case, and all of `line` when it holds none.
fn from_position(line string) string {
	lower := line.to_lower()
	for i in 0 .. line.len {
		a := digits_end(line, i)
		if a == i || a >= line.len || line[a] != `:` {
			continue
		}
		b := digits_end(line, a + 1)
		if b > a + 1 && lower[b..].starts_with(': error:') {
			return line[i..]
		}
	}
	return line
}

check_args()
vlang := opt('-Vlang', '')
review := opt('-Review', '')
vexe := opt('-V', '')
if vlang == '' || review == '' || vexe == '' {
	eprintln(usage)
	exit(2)
}
filec := os.join_path(vlang, 'vlib', 'os', 'file.c.v')
vprobe := os.join_path(review, 'probes', 'vprobe.v')
need('-Vlang', filec, false)
need('-Review', vprobe, false)
work := os.join_path(os.temp_dir(), 'rev171_compile_drops')
os.mkdir_all(work) or { panic(err) }
rows := [
	Row{'control: unchanged', filec, 112, '\$if', '\$if'},
	Row{'file.c.v:112 old first', filec, 112, '\$if freestanding || ', ''},
	Row{'file.c.v:112 new first', filec, 112, 'freestanding || ', ''},
	Row{'file.c.v:112 second', filec, 112, ' || syscalls', ''},
	Row{'file.c.v:127 old first', filec, 127, '\$if !freestanding && ', ''},
	Row{'file.c.v:127 new first', filec, 127, '!freestanding && ', ''},
	Row{'file.c.v:127 second', filec, 127, ' && !syscalls', ''},
	Row{'vprobe.v exit old first', vprobe, 0, 'if survived > 0 || ', ''},
	Row{'vprobe.v exit new first', vprobe, 0, 'survived > 0 || ', ''},
	Row{'vprobe.v exit old last', vprobe, 0, ' || unstable_count > 0 { 1 } else { 0 }', ''},
	Row{'vprobe.v exit new last', vprobe, 0, ' || unstable_count > 0', ''},
]
for r in rows {
	name, src, find, rep := r.name, r.src, r.find, r.rep
	mut lines := os.read_lines(src) or { panic(err) }
	mut ln := r.line
	if ln == 0 {
		for i, line in lines {
			if line.contains(exit_line) {
				ln = i + 1
				break
			}
		}
	}
	// With no line found, the .ps1 took the last line of the file and called it line 0.
	at := if ln == 0 { lines.len - 1 } else { ln - 1 }
	before := if at >= 0 && at < lines.len { lines[at] } else { '' }
	if at < 0 || at >= lines.len || !before.contains(find) {
		println('${name}: FIND NOT ON LINE ${ln}: ${before}')
		continue
	}
	lines[at] = before.replace(find, rep)
	folder := os.join_path(work, os.file_name(src).all_before_last('.'))
	if os.exists(folder) {
		os.rmdir_all(folder) or { panic(err) }
	}
	mut target := folder
	mut flags := ['-check']
	if src == filec {
		// file.c.v is part of module os: check the whole module folder.
		os.cp_all(os.dir(src), folder, true) or { panic(err) }
		os.write_file(os.join_path(folder, 'file.c.v'), lines.join('\n') + '\n') or { panic(err) }
		flags = ['-shared', '-check']
	} else {
		os.mkdir_all(folder) or { panic(err) }
		target = os.join_path(folder, 'vprobe.v')
		os.write_file(target, lines.join('\n') + '\n') or { panic(err) }
	}
	mut args := flags.clone()
	args << target
	code, out := run(vexe, args)
	shown := '[line ${ln}: ${lines[at].trim_space()}]'
	if code == 0 {
		println('${name}: OK  ${shown}')
		continue
	}
	mut first := ''
	mut any := ''
	for line in out.split('\n') {
		if any == '' && line.trim_space() != '' {
			any = line
		}
		if line.to_lower().contains('error:') {
			first = line
			break
		}
	}
	if first == '' {
		// No error line, as when the compiler cannot be started: the first line that holds text.
		first = any
	}
	println('${name}: ${from_position(first.trim_space())}  ${shown}')
}
