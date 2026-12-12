// Applies one hand mutant at a time to the worktree, builds vmut.exe, then runs the tests with
// vmut.exe, puts the file back, and prints which test functions failed.
// trace: for mutant A, file = vlib/v/gen/c/cleanc.v, old = "g.trim_defers(defer_start)" (one occurrence
//        inside the .block case), to = "", vmut.exe is built from the mutated tree, the e2e test is run
//        with vmut.exe, and the file gets its text back when the tests end.
// controls: mutant NONE (no edit) must pass every test; mutant D (no-C-type check disabled) must fail
//           test_block_expression_value_with_no_c_type_is_an_error.
// Usage: v mutants.vsh [-Only NONE,D] [-TestFiles a,b] [-Root <vlang worktree>] [-Out <folder>]
//   Without -Root or -Out, the path is the one of the run that made the output_mutant_*.txt files.
//   Any other argument, an option given twice or one with no value ends the script with exit 2,
//   and so does a -Root folder that is not there.
// Converted from mutants.ps1, which made those outputs.
import os

const options = ['-only', '-testfiles', '-root', '-out']
const usage = 'usage: v mutants.vsh [-Only NONE,D] [-TestFiles a,b] [-Root <vlang worktree>] [-Out <folder>]'

// Mutant is one hand mutant: its id, the file it changes under the worktree, the text that must
// stand there exactly once, and the text that takes its place. NONE has no file.
struct Mutant {
	id   string
	file string
	old  string
	to   string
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

// kept reports whether `line` of a test log is one that is shown: it holds `assert` or `error:`,
// or `FAIL` and after it `_test.v` or `test_` with an ASCII letter, a digit or an underscore
// behind (the .ps1 took a letter of any script there). Letters count in any case, as they did in
// the .ps1.
fn kept(line string) bool {
	lower := line.to_lower()
	if lower.contains('assert') || lower.contains('error:') {
		return true
	}
	at := lower.index('fail') or { return false }
	rest := lower[at + 4..]
	if rest.contains('_test.v') {
		return true
	}
	mut from := 0
	for from < rest.len {
		next := from + (rest[from..].index('test_') or { return false }) + 5
		if next < rest.len && (rest[next].is_alnum() || rest[next] == `_`) {
			return true
		}
		from = next
	}
	return false
}

// run_mutant puts mutant `m` in place, builds vmut.exe from the tree at `root` and, when that
// build passes, runs `tests` with it from `root`. `path` is the file `m` changes and `text` what
// it holds now; both are '' for a mutant with no file. When the function returns, by whichever
// way, a file that no longer holds `text` gets it back; when that write fails, the script says so
// and stops with exit 1. The logs go to `out`. It returns the exit code of the build (that of a
// program that could not be started is not 0 either), that of the tests (-1 when they did not
// run), and the test log; it returns an error when the mutant could not be written.
fn run_mutant(m Mutant, path string, text string, root string, out string, tests []string) !(int, int, string) {
	defer {
		if path != '' && (os.read_file(path) or { '' }) != text {
			os.write_file(path, text) or {
				eprintln('${m.id}: NOT RESTORED: ${path}: ${err}')
				exit(1)
			}
		}
	}
	if path != '' {
		os.write_file(path, text.replace(m.old, m.to)) or {
			return error('the mutant was not written: ${err}')
		}
	}
	// The mutant stays in place until the tests end: unit tests of v.gen.c compile it from source.
	built, build_log := run(os.join_path(root, 'v_final.exe'), ['-o', os.join_path(root, 'vmut.exe'),
		os.join_path(root, 'cmd', 'v')])
	os.write_file(os.join_path(out, '${m.id}.build.log'), build_log) or {
		println('${m.id}: the build log was not written: ${err}')
	}
	if built != 0 {
		return built, -1, ''
	}
	back := os.getwd()
	os.chdir(root) or {
		println('${m.id}: cannot enter ${root}: ${err}')
		return built, -1, ''
	}
	mut args := ['test']
	args << tests
	rc, test_log := run(os.join_path(root, 'vmut.exe'), args)
	os.chdir(back) or { println('${m.id}: cannot return to ${back}: ${err}') }
	os.write_file(os.join_path(out, '${m.id}.test.log'), test_log) or {
		println('${m.id}: the test log was not written: ${err}')
	}
	return built, rc, test_log
}

check_args()
only := opt('-Only', '').to_lower().split(',').filter(it != '')
// Both folders are made absolute, since run_mutant changes into `root` for the tests.
root := os.abs_path(opt('-Root', 'S:\\repo\\vlang-wt\\comptime-if-defer'))
out := os.abs_path(opt('-Out', 'S:\\temp\\claude\\s\\584420986347\\scratchpad\\adv_mutants'))
need('-Root', root, true)
os.mkdir_all(out) or { panic(err) }
mutants := [
	Mutant{
		id: 'NONE'
	},
	Mutant{
		id:   'D'
		file: 'vlib/v/gen/c/fn.v'
		old:  'if c_type.len == 0 {'
		to:   'if false {'
	},
	Mutant{
		id:   'A'
		file: 'vlib/v/gen/c/cleanc.v'
		old:  '\t\t\t\tg.trim_defers(defer_start)\n\t\t\t} else if node.children_count > 0 {'
		to:   '\t\t\t} else if node.children_count > 0 {'
	},
	Mutant{
		id:   'B'
		file: 'vlib/v/gen/c/cleanc.v'
		old:  "defer_start := g.defers.len\n\t\t\t\tg.write('({')"
		to:   "defer_start := 0\n\t\t\t\tg.write('({')"
	},
	Mutant{
		id:   'E'
		file: 'vlib/v/gen/c/stmt.v'
		old:  'fn (mut g FlatGen) gen_loop_control_defers(label string, defer_end int) {\n\tg.gen_defers_range(g.branch_target_loop_defer_start(label), defer_end)\n}'
		to:   'fn (mut g FlatGen) gen_loop_control_defers(label string, defer_end int) {\n\t_ = label\n\t_ = defer_end\n}'
	},
	Mutant{
		id:   'C'
		file: 'vlib/v/gen/c/fn.v'
		old:  'value_type := g.usable_expr_type(value_id)\n\tc_type := g.value_c_type(value_type)'
		to:   'value_type := g.usable_expr_type(value_id)\n\tc_type := g.tc.c_type(value_type)'
	},
]
mut tests := ['vlib/v/tests/defer/defer_in_comptime_if_expr_test.v',
	'vlib/v/gen/c/block_expr_defer_test.v']
given := opt('-TestFiles', '').split(',').filter(it != '')
if given.len > 0 {
	tests = given.clone()
}
for m in mutants {
	if only.len > 0 && m.id.to_lower() !in only {
		continue
	}
	mut path := ''
	mut text := ''
	if m.file != '' {
		path = os.join_path(root, m.file)
		text = os.read_file(path) or {
			// The .ps1 stopped here with a PowerShell error.
			println('${m.id}: cannot read ${path}, skipped: ${err}')
			continue
		}
		count := text.count(m.old)
		if count != 1 {
			println('${m.id}: old text found ${count} times, skipped')
			continue
		}
		os.write_file(os.join_path(out, '${m.id}.orig'), text) or { panic(err) }
	}
	built, rc, test_log := run_mutant(m, path, text, root, out, tests) or {
		println('${m.id}: ${err}')
		continue
	}
	if built != 0 {
		println('${m.id}: build failed (${built}), see ${os.join_path(out, m.id + '.build.log')}')
		continue
	}
	println('${m.id}: test exit ${rc}')
	mut shown := 0
	for line in test_log.split_into_lines() {
		if shown < 6 && kept(line) {
			println('    ${line.trim_space()}')
			shown++
		}
	}
}
