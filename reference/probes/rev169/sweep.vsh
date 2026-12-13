// Runs the committed (old) and the reworked (new) watchdog test with one extra environment variable
// whose NAME=value entry has each length from 60 to 140, and counts the failing runs of each.
// trace: for length 103 the variable ZQ_COLLIDE gets 103 - 11 = 92 'a' characters ('ZQ_COLLIDE=' is 11
//   long); old.exe and new.exe run with it; a run whose output has 'Left value' counts as a failure.
// controls: with no extra variable both old.exe and new.exe pass; the old test at entry length 99 or
//   103 failed for the refuters with [5, 0, 0, 0, 5] (it depends on the pid digits, so not every run).
// Usage: v sweep.vsh [-Wt <vlang worktree>] [-Out <scratch folder>]
//   Without an option, its path is the one of the run that made output_sweep_windows.txt.
//   Any other argument, an option given twice or one with no value ends the script with exit 2,
//   and so does a folder that is not there.
// Converted from sweep.ps1, which made that output.
import os

const test_rel = 'vlib/gg/multiwindow_probe_watchdog_allocations_windows_test.c.v'
const old_rel = 'vlib/gg/zz_sweep_tmp/old_allocations_windows_test.c.v'
const build_flags = ['-gc', 'none', '-d', 'track_heap', '-nocache', '-o']
const options = ['-wt', '-out']
const usage = 'usage: v sweep.vsh [-Wt <vlang worktree>] [-Out <scratch folder>]'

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

// build_old makes the folder `tmp`, copies the file `from` into it under the name of `old_rel`,
// and runs `vexe` with `flags`. The folder is removed again when the function returns, by
// whichever way; a removal that fails is printed. It returns the exit code and the output of
// `vexe`, and an error when the folder cannot be made or the file cannot be copied.
fn build_old(vexe string, tmp string, from string, flags []string) !(int, string) {
	os.mkdir_all(tmp)!
	defer {
		os.rmdir_all(tmp) or { println('not removed: ${tmp}: ${err}') }
	}
	os.cp(from, os.join_path(tmp, os.file_name(old_rel)))!
	return run(vexe, flags)
}

// run starts the program at `exe` with `args` and returns its exit code and its output: stdout
// and stderr together, in the order written.
fn run(exe string, args []string) (int, string) {
	mut parts := [exe]
	parts << args
	res := os.exec(parts)
	return res.exit_code, res.output
}

// stdout_of starts the program at `exe` with `args` and returns its exit code and what it wrote
// to stdout. What it wrote to stderr is read and dropped, after stdout has ended: a program that
// writes much to stderr never returns (60,000 characters returned in a run, 1,000,000 did not).
fn stdout_of(exe string, args []string) (int, string) {
	mut p := os.new_process(exe)
	p.set_args(args)
	p.set_redirect_stdio()
	p.run()
	text := p.stdout_slurp()
	p.stderr_slurp()
	p.wait()
	code := p.code
	p.close()
	return code, text
}

// left_value returns the text between the first two backticks after the first `Left value` in
// `text`, the two words in any case; it is none when the words or the backticks are missing.
fn left_value(text string) ?string {
	words := 'left value'
	at := text.to_lower().index(words) or { return none }
	rest := text[at + words.len..]
	a := rest.index('`') or { return none }
	b := rest[a + 1..].index('`') or { return none }
	return rest[a + 1..a + 1 + b]
}

check_args()
// Both folders are made absolute, since the script changes into `wt` below.
wt := os.abs_path(opt('-Wt', 'S:\\repo\\vlang-wt\\vlib-to-wide-leaks'))
out := os.abs_path(opt('-Out', 'S:\\temp\\claude\\s\\234395325191\\scratchpad\\wdmut'))
need('-Wt', wt, true)
need('-Out', out, true)
vexe := os.join_path(wt, 'v.exe')
os.chdir(wt) or { panic(err) }
git := os.find_abs_path_of_executable('git') or { panic(err) }
shown, committed := stdout_of(git, ['show', 'HEAD:${test_rel}'])
if shown != 0 {
	// The .ps1 went on here with an empty test file.
	println('git show HEAD:${test_rel} failed (${shown}), so no run is made')
	exit(1)
}
os.write_file(os.join_path(out, 'old_test.c.v'), committed) or { panic(err) }
tmp := os.join_path(wt, 'vlib', 'gg', 'zz_sweep_tmp')
mut flags := build_flags.clone()
flags << [os.join_path(out, 'old.exe'), old_rel]
old_build, old_text := build_old(vexe, tmp, os.join_path(out, 'old_test.c.v'), flags) or {
	panic(err)
}
if old_text != '' {
	println(old_text.trim_right('\r\n'))
}
println('old build ${old_build}')
flags = build_flags.clone()
flags << [os.join_path(out, 'new.exe'), test_rel]
new_build, new_text := run(vexe, flags)
if new_text != '' {
	println(new_text.trim_right('\r\n'))
}
println('new build ${new_build}')
if old_build != 0 || new_build != 0 {
	// The .ps1 went on here and reported `pass` for a test program that was never built.
	println('a test did not build, so no run is made')
	exit(1)
}
mut no_result := false
for exe in ['old', 'new'] {
	code, o := run(os.join_path(out, '${exe}.exe'), [])
	// The .ps1 printed `pass` for every run without `Left value`, one that did not start included.
	println('control ${exe} no extra variable: ' + if o.to_lower().contains('left value') {
		'FAIL'
	} else if code != 0 {
		no_result = true
		'no result (exit ${code})'
	} else {
		'pass'
	})
}
if no_result {
	println('a control gave no result, so no length is run')
	exit(1)
}
mut fails := {
	'old': []string{}
	'new': []string{}
}
for n in 60 .. 141 {
	os.setenv('ZQ_COLLIDE', 'a'.repeat(n - 11), true)
	for exe in ['old', 'new'] {
		_, o := run(os.join_path(out, '${exe}.exe'), [])
		if value := left_value(o) {
			fails[exe] << '${n} ${value}'
		}
	}
}
os.unsetenv('ZQ_COLLIDE')
for exe in ['old', 'new'] {
	println('${exe} failures: ${fails[exe].len}')
	for line in fails[exe] {
		println(line)
	}
}
