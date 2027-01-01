#!/usr/bin/env -S v

// Cases for tests/run_fixtures.vsh: scratch trees of tiny detectors whose right verdict is
// known, and the exact line and exit code the fixture suite must give for each. A suite that
// passes a detector which always exits 0, or one that panics, hangs or calls git, fails here.
//
// Usage: v tests/fixture_suite/run.vsh      (from anywhere; exits 1 when a case fails)
//
// The suite is copied into each scratch tree and built once there, so it reads that tree and
// not this repository. The first two cases are controls, and the run stops when one is wrong.
// It needs `v` and `git`, and no bash; on Linux and macOS also `mkfifo` and `sh`. The cases of the
// runner smoke checks run on Linux and macOS only (on Windows one case sees the runner's checks
// fail in a tree with no runner, and missing_rows sees them fail when they end early), and the
// case of a machine with no compiler is left out where git lies in a folder that also holds `v`;
// each prints what it left out.
import os
import time

const limit = 10 * time.minute
const repo_root = os.real_path(os.join_path(@DIR, '..', '..')).replace('\\', '/')
const is_windows = os.user_os() == 'windows'
const vexe = @VEXE
const bad_file = 'module main\n\n// BAD\n'
const good_file = 'module main\n'
// A detector that flags a file with the word BAD in it, and never reads its second argument.
const flags_bad = "module main\n\nimport os\n\nfn main() {\n\tif os.args.len < 2 {\n\t\texit(2)\n\t}\n\ttext := os.read_file(os.args[1]) or { '' }\n\tif text.contains('BAD') {\n\t\tprintln('FOUND bad')\n\t\texit(1)\n\t}\n}\n"

struct Out {
	code int
	out  string
}

struct T {
mut:
	work  string
	n     int
	fails int
}

// stderr_of reads the stderr of `p` to its end.
fn stderr_of(mut p os.Process) string {
	return p.stderr_slurp()
}

// stdout_of reads the stdout of `p` to its end.
fn stdout_of(mut p os.Process) string {
	return p.stdout_slurp()
}

// start runs the program `exe` with `args` and the environment `env`, and returns its exit
// code and its stdout followed by its stderr. One still running after `limit` is ended, and
// its code is then -2.
fn start(exe string, args []string, env map[string]string) Out {
	mut p := os.new_process(exe)
	p.set_args(args)
	p.set_environment(env)
	p.set_redirect_stdio()
	p.run()
	err_reader := spawn stderr_of(mut p)
	out_reader := spawn stdout_of(mut p)
	watch := time.new_stopwatch()
	for p.is_alive() && watch.elapsed() < limit {
		time.sleep(2 * time.millisecond)
	}
	late := p.is_alive()
	if late {
		p.signal_kill()
	}
	out := out_reader.wait()
	errs := err_reader.wait()
	p.wait()
	code := if late { -2 } else { p.code }
	p.close()
	return Out{code, out + errs}
}

// put writes `text` to `path`, making its folder, or stops the run.
fn put(path string, text string) {
	os.mkdir_all(os.dir(path)) or {
		eprintln('cannot make the folder of ${path}: ${err}')
		exit(2)
	}
	os.write_file(path, text) or {
		eprintln('cannot write ${path}: ${err}')
		exit(2)
	}
}

// drop removes the variable `name`, given in upper case, from `env`. Windows may spell it
// otherwise (Path), and a second entry PATH would not replace that one: the program started
// would still read it. So every spelling is removed there.
fn drop(mut env map[string]string, name string) {
	for old in env.keys() {
		if old == name || (is_windows && old.to_upper() == name) {
			env.delete(old)
		}
	}
}

// env_with is this run's environment with `over` set in it and without DETECT_V, so the
// suite takes `v` from PATH unless a case names another compiler.
fn env_with(over map[string]string) map[string]string {
	mut env := os.environ()
	for name in ['DETECT_V', 'VERBOSE', 'FIXTURE_TIMEOUT', 'FIXTURE_WORK', 'FIXTURE_SMOKE_ONLY'] {
		drop(mut env, name)
	}
	for name, value in over {
		drop(mut env, name)
		env[name] = value
	}
	return env
}

// env_names checks env_with: a variable it removes, set here first, is gone, and one given in
// `over` is there once. Only Windows reads two spellings of a name as one, so there the
// variables are set in lower case. It leaves them set, so it runs last.
fn (mut t T) env_names() {
	spellings := if is_windows {
		['detect_v', 'verbose', 'fixture_timeout', 'fixture_work', 'fixture_smoke_only']
	} else {
		['DETECT_V', 'VERBOSE', 'FIXTURE_TIMEOUT', 'FIXTURE_WORK', 'FIXTURE_SMOKE_ONLY']
	}
	for name in spellings {
		// Windows keeps the spelling of a variable that is already set.
		os.unsetenv(name)
		os.setenv(name, 'x', true)
	}
	before := os.environ()
	unset := spellings.filter(it !in before)
	t.check('env_names has set the settings of the suite', unset.len == 0, '${unset} not set')
	bare := env_with({})
	kept := spellings.filter(it in bare)
	t.check('env_with removes the settings of the suite', kept.len == 0, '${kept} left')
	// A child can inherit two spellings of one name on Windows, which os.setenv cannot make.
	mut twice := {
		'FIXTURE_CASE': '1'
		'Fixture_Case': '2'
		'fixture_case': '3'
	}
	drop(mut twice, 'FIXTURE_CASE')
	others := if is_windows { []string{} } else { ['Fixture_Case', 'fixture_case'] }
	t.check('drop removes every spelling of a name on Windows', twice.keys() == others,
		'${twice.keys()} left, expected ${others}')
	os.unsetenv('Fixture_Case')
	os.setenv('Fixture_Case', 'kept', true)
	env := env_with({
		'FIXTURE_NEW':  'one'
		'FIXTURE_CASE': 'two'
	})
	// Exact names only: whoever runs the suite may export another spelling, which is a
	// variable of its own on Linux and macOS.
	got := ['FIXTURE_CASE', 'FIXTURE_NEW', 'Fixture_Case'].filter(it in env).map('${it}=${env[it]}')
	want := if is_windows {
		['FIXTURE_CASE=two', 'FIXTURE_NEW=one']
	} else {
		['FIXTURE_CASE=two', 'FIXTURE_NEW=one', 'Fixture_Case=kept']
	}
	t.check('env_with sets a variable without a second spelling of it on Windows', got == want,
		'${got}, expected ${want}')
}

fn (mut t T) check(name string, ok bool, detail string) {
	t.n++
	if ok {
		println('  ok: ${name}')
	} else {
		t.fails++
		println('  FAIL: ${name}: ${detail}')
	}
}

// has checks that `out` holds the whole line `line`.
fn (mut t T) has(name string, out string, line string) {
	t.check(name, line in out.split_into_lines(), 'no line "${line}" in:\n${out}')
}

// lacks checks that no line of `out` holds `part`.
fn (mut t T) lacks(name string, out string, part string) {
	t.check(name, !out.split_into_lines().any(it.contains(part)), 'a line holds "${part}" in:\n${out}')
}

// before checks that `out` holds the whole lines `first` and `second`, in that order.
fn (mut t T) before(name string, out string, first string, second string) {
	lines := out.split_into_lines()
	a := lines.index(first)
	b := lines.index(second)
	t.check(name, a >= 0 && b > a, 'lines ${a} and ${b}: "${first}" is not before "${second}" in:\n${out}')
}

// tree makes an empty scratch tree called `name` with the suite in it, builds the suite there
// and returns the tree and the built suite.
fn (t &T) tree(name string) (string, string) {
	top := '${t.work}/${name}'
	os.mkdir_all('${top}/tests') or {
		eprintln('cannot make ${top}/tests: ${err}')
		exit(2)
	}
	os.mkdir_all('${top}/detectors') or {
		eprintln('cannot make ${top}/detectors: ${err}')
		exit(2)
	}
	os.cp('${repo_root}/tests/run_fixtures.vsh', '${top}/tests/run_fixtures.vsh') or {
		eprintln('cannot copy the suite to ${top}: ${err}')
		exit(2)
	}
	return top, build_suite(top)
}

// build_suite builds the suite of the tree `top` and returns the program, or stops the run.
fn build_suite(top string) string {
	bin := '${top}/suite' + if is_windows { '.exe' } else { '' }
	built := start(@VEXE, ['-skip-running', '-o', bin, '${top}/tests/run_fixtures.vsh'],
		os.environ())
	if built.code != 0 || !os.is_file(bin) {
		eprintln('the suite does not build in ${top}:\n${built.out}')
		exit(2)
	}
	return bin
}

// detector writes the detector `name` with the source `src` into the tree `dir`.
fn detector(dir string, name string, src string) {
	put('${dir}/detectors/${name}.v', src)
}

// pair gives the detector `name` in the tree `dir` one known_bad and one known_good case, each
// of one file.
fn pair(dir string, name string) {
	put('${dir}/tests/${name}/known_bad/one/x.v', bad_file)
	put('${dir}/tests/${name}/known_good/one/x.v', good_file)
}

// verdicts builds the tree of named detectors and checks the line the suite gives for each.
fn (mut t T) verdicts() {
	dir, suite := t.tree('verdicts')
	main_of := fn (body string) string {
		return 'module main\n\nimport os\nimport time\n\nfn main() {\n\t_ = time.now()\n\tif os.args.len > 99 {\n\t\treturn\n\t}\n${body}}\n'
	}
	detector(dir, 'detect_good', flags_bad)
	pair(dir, 'detect_good')
	detector(dir, 'detect_noop', main_of('\texit(0)\n'))
	pair(dir, 'detect_noop')
	// The two controls run first, alone: a correct detector passes, a no-op one fails.
	good := start(suite, ['detect_good'], env_with({
		'VERBOSE': '1'
	}))
	noop := start(suite, ['detect_noop'], env_with({
		'VERBOSE': '1'
	}))
	t.check('control: a correct detector passes', good.code == 0
		&& '=== fixtures: 2 passed, 0 failed, 0 skipped ===' in good.out.split_into_lines(),
		'exit ${good.code}:\n${good.out}')
	t.check('control: a detector that never flags fails', noop.code == 1
		&& '  [FAIL] detect_noop/known_bad/one [v]: exit 0, expected 1' in noop.out.split_into_lines(),
		'exit ${noop.code}:\n${noop.out}')
	if t.fails > 0 {
		println('a control failed; no other case means anything')
		return
	}

	detector(dir, 'detect_always', main_of('\texit(1)\n'))
	pair(dir, 'detect_always')
	detector(dir, 'detect_panics', main_of("\tpanic('on purpose')\n"))
	pair(dir, 'detect_panics')
	detector(dir, 'detect_hangs', main_of('\ttime.sleep(40 * time.second)\n'))
	pair(dir, 'detect_hangs')
	// It scans its second argument too, which the suite sets to a known_bad file for a
	// known_good case of one file.
	detector(dir, 'detect_reads_base', main_of("\tfor arg in os.args[1..] {\n\t\tif arg != '' && (os.read_file(arg) or { '' }).contains('BAD') {\n\t\t\texit(1)\n\t\t}\n\t}\n"))
	pair(dir, 'detect_reads_base')
	detector(dir, 'detect_out', main_of("\tprintln('NOTE scanned')\n\tif (os.read_file(os.args[1]) or { '' }).contains('BAD') {\n\t\tprintln('line 3: thing')\n\t\texit(1)\n\t}\n"))
	put('${dir}/tests/detect_out/known_bad/match/x.v', bad_file)
	put('${dir}/tests/detect_out/known_bad/match/expect_out', 'line [0-9]+: thing$')
	put('${dir}/tests/detect_out/known_bad/nomatch/x.v', bad_file)
	put('${dir}/tests/detect_out/known_bad/nomatch/expect_out', 'zzz\n')
	put('${dir}/tests/detect_out/known_good/quiet/x.v', good_file)
	put('${dir}/tests/detect_out/known_good/quiet/expect_out', 'line [0-9]+')
	put('${dir}/tests/detect_out/known_good/leaks/x.v', good_file)
	put('${dir}/tests/detect_out/known_good/leaks/expect_out', 'NOTE')
	// The same words on one stream each: `expect_stdout` and `expect_stderr` read one stream.
	detector(dir, 'detect_streams', main_of("\tprintln('TO-OUT')\n\teprintln('TO-ERR')\n\tif (os.read_file(os.args[1]) or { '' }).contains('BAD') {\n\t\texit(1)\n\t}\n"))
	for row in [['known_bad', 'out', 'expect_stdout', 'TO-OUT'],
		['known_bad', 'out-moved', 'expect_stdout', 'TO-ERR'],
		['known_bad', 'err', 'expect_stderr', 'TO-ERR'],
		['known_bad', 'err-moved', 'expect_stderr', 'TO-OUT'],
		['known_bad', 'posix', 'expect_stderr', 'TO[[:punct:]]ERR'],
		['known_good', 'quiet', 'expect_stdout', 'TO-ERR'],
		['known_good', 'leaks', 'expect_stderr', 'TO-ERR']] {
		put('${dir}/tests/detect_streams/${row[0]}/${row[1]}/x.v', if row[0] == 'known_bad' {
			bad_file
		} else {
			good_file
		})
		put('${dir}/tests/detect_streams/${row[0]}/${row[1]}/${row[2]}', row[3] + '\n')
	}
	detector(dir, 'detect_rc', main_of("\tif (os.read_file(os.args[1]) or { '' }).contains('BAD') {\n\t\texit(3)\n\t}\n"))
	pair(dir, 'detect_rc')
	put('${dir}/tests/detect_rc/known_bad/one/expect_rc', '3\n')
	put('${dir}/tests/detect_rc/known_bad/notnum/x.v', bad_file)
	put('${dir}/tests/detect_rc/known_bad/notnum/expect_rc', 'abc\n')
	put('${dir}/tests/detect_rc/known_bad/empty/x.v', bad_file)
	put('${dir}/tests/detect_rc/known_bad/empty/expect_rc', '')
	// It flags a run with no arguments, and one whose arguments are exactly p.v and q.v.
	detector(dir, 'detect_args', main_of("\tif os.args.len == 1 || os.args[1..] == ['p.v', 'q.v'] {\n\t\texit(1)\n\t}\n"))
	put('${dir}/tests/detect_args/known_bad/none/x.v', good_file)
	put('${dir}/tests/detect_args/known_bad/none/args', '')
	put('${dir}/tests/detect_args/known_bad/listed/z.v', good_file)
	put('${dir}/tests/detect_args/known_bad/listed/args', 'p.v\n\nq.v\n')
	put('${dir}/tests/detect_args/known_good/default/z.v', good_file)
	// An `args` file's own lines are the arguments. With no `args` file the case files are, and a
	// second argument is added only where there is exactly one case file.
	put('${dir}/tests/detect_args/known_good/other/z.v', good_file)
	put('${dir}/tests/detect_args/known_good/other/args', 'r.v\n')
	put('${dir}/tests/detect_args/known_bad/empty/expect_rc', '1\n')
	// Two case files and no args file: both are arguments, in order, and nothing is added. A
	// link and a FIFO beside them are no case files.
	two := '${dir}/tests/detect_args/known_bad/two'
	put('${two}/q.v', good_file)
	put('${two}/p.v', good_file)
	if !is_windows {
		os.symlink('${two}/p.v', '${two}/a.v') or {
			eprintln('cannot make the link ${two}/a.v: ${err}')
			exit(2)
		}
		mkfifo := os.find_abs_path_of_executable('mkfifo') or { '' }
		if mkfifo == '' || start(mkfifo, ['${two}/b'], os.environ()).code != 0 {
			eprintln('cannot make the FIFO ${two}/b')
			exit(2)
		}
	}
	// It flags a run of exactly two arguments whose second one is empty: the form a known_bad
	// case of one file gets, and a known_good one does not.
	detector(dir, 'detect_second', main_of("\tif os.args.len == 3 && os.args[2] == '' {\n\t\texit(1)\n\t}\n"))
	pair(dir, 'detect_second')
	// A file beside the case folders is no case.
	put('${dir}/tests/detect_good/known_bad/notes.txt', 'not a case\n')
	// It flags a folder that is a git repo on branch feature with a branch master, holding x.v
	// and no control file.
	detector(dir, 'detect_repo', main_of("\thead := (os.read_file('.git/HEAD') or { '' }).trim_space()\n\tif head == 'ref: refs/heads/feature' && os.is_file('.git/refs/heads/master') && os.is_file('x.v') && !os.exists('needs_git') {\n\t\texit(1)\n\t}\n"))
	pair(dir, 'detect_repo')
	// Nothing but control files: the repo of the case has nothing to commit.
	put('${dir}/tests/detect_repo/known_bad/norepo/needs_git', '')
	// An exit code above the one a case ended at the limit gets.
	detector(dir, 'detect_high', main_of("\tif (os.read_file(os.args[1]) or { '' }).contains('BAD') {\n\t\texit(130)\n\t}\n"))
	pair(dir, 'detect_high')
	put('${dir}/tests/detect_repo/known_bad/one/needs_git', '')
	// It prints the folder it runs in and then 30 more lines, and never flags.
	detector(dir, 'detect_where', main_of("\tprintln('CWD ' + os.getwd().replace('\\\\', '/'))\n\tfor i in 2 .. 32 {\n\t\tprintln('L' + i.str())\n\t}\n"))
	put('${dir}/tests/detect_where/known_bad/one/x.v', bad_file)
	put('${dir}/tests/detect_where/known_bad/one/needs_git', '')
	detector(dir, 'detect_nobad', main_of('\texit(0)\n'))
	put('${dir}/tests/detect_nobad/known_good/one/x.v', good_file)
	detector(dir, 'detect_nocompile', 'module main\n\nfn main() {\n\tno_such_function()\n}\n')
	pair(dir, 'detect_nocompile')
	pair(dir, 'detect_nosource')
	detector(dir, 'detect_posix', flags_bad)
	pair(dir, 'detect_posix')
	put('${dir}/tests/detect_posix/known_bad/one/expect_out', 'FOUND[[:space:]]+bad')

	all := start(suite, ['detect_good', 'detect_noop', 'detect_always', 'detect_panics', 'detect_hangs',
		'detect_reads_base', 'detect_out', 'detect_rc', 'detect_args', 'detect_second', 'detect_repo',
		'detect_nobad', 'detect_nocompile', 'detect_nosource', 'detect_nodir/', 'detect_posix',
		'detect_streams', 'detect_high'],
		env_with({
			'VERBOSE':         '1'
			'FIXTURE_TIMEOUT': '2'
		}))
	o := all.out
	t.check('a run with failures exits 1', all.code == 1, 'exit ${all.code}')
	t.has('the summary counts every case', o, '=== fixtures: 25 passed, 23 failed, 0 skipped ===')
	t.has('a flagged known_bad case passes', o, '  [ OK ] detect_good/known_bad/one [v] (exit 1)')
	t.has('a clean known_good case passes', o, '  [ OK ] detect_good/known_good/one [v] (exit 0)')
	t.has('a detector that always flags fails its known_good case', o, '  [FAIL] detect_always/known_good/one [v]: exit 1, expected 0')
	t.has('a panic fails a known_bad case though it exits 1', o, '  [FAIL] detect_panics/known_bad/one [v]: the detector panicked')
	t.has('a panic fails a known_good case with both reasons', o, '  [FAIL] detect_panics/known_good/one [v]: exit 1, expected 0; the detector panicked')
	t.has('a detector that hangs is ended at the limit', o, '  [FAIL] detect_hangs/known_bad/one [v]: timed out after 2s')
	t.has('a detector that scans its second argument fails', o, '  [FAIL] detect_reads_base/known_good/one [v]: exit 1, expected 0')
	t.has('a detector that scans its second argument still flags', o, '  [ OK ] detect_reads_base/known_bad/one [v] (exit 1)')
	t.has('expect_out that matches a known_bad output', o, '  [ OK ] detect_out/known_bad/match [v] (exit 1)')
	t.has('expect_out that no line of a known_bad output matches', o, '  [FAIL] detect_out/known_bad/nomatch [v]: output did not match /zzz/')
	t.has('expect_out that no line of a known_good output matches', o, '  [ OK ] detect_out/known_good/quiet [v] (exit 0)')
	t.has('expect_out that a known_good output matches', o, '  [FAIL] detect_out/known_good/leaks [v]: output matched /NOTE/ but should not')
	t.has('expect_stdout matches a line of stdout', o, '  [ OK ] detect_streams/known_bad/out [v] (exit 1)')
	t.has('expect_stdout does not read stderr', o, '  [FAIL] detect_streams/known_bad/out-moved [v]: stdout did not match /TO-ERR/')
	t.has('expect_stderr matches a line of stderr', o, '  [ OK ] detect_streams/known_bad/err [v] (exit 1)')
	t.has('expect_stderr does not read stdout', o, '  [FAIL] detect_streams/known_bad/err-moved [v]: stderr did not match /TO-OUT/')
	t.has('expect_stderr with a POSIX class fails the case', o, '  [FAIL] detect_streams/known_bad/posix [v]: expect_stderr: the pattern has a POSIX class ([[:name:]]), which regex.pcre does not read')
	t.has('expect_stdout that no line of stdout of a known_good case matches', o, '  [ OK ] detect_streams/known_good/quiet [v] (exit 0)')
	t.has('expect_stderr that a known_good case matches on stderr', o, '  [FAIL] detect_streams/known_good/leaks [v]: stderr matched /TO-ERR/ but should not')
	t.has('expect_rc sets the expected exit code', o, '  [ OK ] detect_rc/known_bad/one [v] (exit 3)')
	t.has('expect_rc that is no number fails the case', o, '  [FAIL] detect_rc/known_bad/notnum [v]: expect_rc is not a number: "abc"')
	t.has('an empty args file means no arguments', o, '  [ OK ] detect_args/known_bad/none [v] (exit 1)')
	t.has('an args file gives its lines, the empty one left out', o, '  [ OK ] detect_args/known_bad/listed [v] (exit 1)')
	t.has('with no args file the case files are the arguments', o, '  [ OK ] detect_args/known_good/default [v] (exit 0)')
	t.has('needs_git runs the case in a repo without the control files', o, '  [ OK ] detect_repo/known_bad/one [v] (exit 1)')
	t.has('a case without needs_git runs in its own folder', o, '  [ OK ] detect_repo/known_good/one [v] (exit 0)')
	t.has('the lines of an args file are the arguments', o, '  [ OK ] detect_args/known_good/other [v] (exit 0)')
	t.has('a case folder with no case file gets no argument', o, '  [ OK ] detect_args/known_bad/empty [v] (exit 1)')
	t.has('a repo that cannot be built is listed as a failure', o, '  - detect_repo/known_bad/norepo [v]: could not build fixture git repo')
	t.has('an exit code above 124 is not a timeout', o, '  [FAIL] detect_high/known_bad/one [v]: exit 130, expected 1')
	t.has('a detector with no known_bad case fails', o, '  [FAIL] detect_nobad: no known_bad case (a no-op detector would pass)')
	t.has('a detector that does not compile fails', o, '  [FAIL] detect_nocompile [v]: does not compile')
	t.has('a detector that does not compile has no implementation', o, '  [FAIL] detect_nocompile: no implementation found')
	t.has('a fixture folder with no detector fails', o, '  [FAIL] detect_nosource: no implementation found')
	t.has('a named detector with no fixture folder fails', o, '  [FAIL] detect_nodir: no tests/detect_nodir/ directory')
	t.has('a pattern with a POSIX class fails the case', o, '  [FAIL] detect_posix/known_bad/one [v]: expect_out: the pattern has a POSIX class ([[:name:]]), which regex.pcre does not read')
	t.has('an empty expect_rc fails the case', o, '  [FAIL] detect_rc/known_bad/empty [v]: expect_rc is not a number: ""')
	t.has('two case files are both arguments, in order, with nothing added', o, '  [ OK ] detect_args/known_bad/two [v] (exit 1)')
	t.has('a known_bad case of one file gets an empty second argument', o, '  [ OK ] detect_second/known_bad/one [v] (exit 1)')
	t.has('a known_good case of one file gets a second argument that is not empty', o,
		'  [ OK ] detect_second/known_good/one [v] (exit 0)')
	t.lacks('a file beside the case folders is no case', o, 'notes.txt')
	t.before('known_bad cases run before known_good ones', o, '  [ OK ] detect_good/known_bad/one [v] (exit 1)',
		'  [ OK ] detect_good/known_good/one [v] (exit 0)')
	t.before('cases run in the order of their names', o, '  [ OK ] detect_out/known_bad/match [v] (exit 1)',
		'  [FAIL] detect_out/known_bad/nomatch [v]: output did not match /zzz/')
	t.before('detectors run in the order they are named', o, '  [ OK ] detect_good/known_good/one [v] (exit 0)',
		'  [FAIL] detect_noop/known_bad/one [v]: exit 0, expected 1')
	t.before('every failure is listed again at the end, in order', o, '  - detect_noop/known_bad/one [v]: exit 0, expected 1',
		'  - detect_posix/known_bad/one [v]: expect_out: the pattern has a POSIX class ([[:name:]]), which regex.pcre does not read')
	t.lacks('named detectors run no coverage check', o, 'not fixtured')
	t.lacks('named detectors run no smoke check', o, 'runner-smoke')

	// Every program the suite starts is released: with few open files allowed, a suite that
	// keeps the pipes of each one runs out of them.
	if !is_windows {
		sh := os.find_abs_path_of_executable('sh') or { '' }
		few := start(sh, ['-c', 'ulimit -n 40; exec "$0" "$@"', suite, 'detect_good', 'detect_noop',
			'detect_always', 'detect_reads_base', 'detect_out', 'detect_rc', 'detect_args',
			'detect_second', 'detect_repo'], env_with({}))
		t.has('with few open files allowed the cases still run', few.out, '=== fixtures: 19 passed, 8 failed, 0 skipped ===')
	}

	// A failed case shows the first 30 lines of the detector's output, and a needs_git case
	// runs below the scratch folder FIXTURE_WORK names, which is removed at the end.
	fw := '${t.work}/fw'
	os.mkdir_all(fw) or {
		eprintln('cannot make ${fw}: ${err}')
		exit(2)
	}
	fw_real := os.real_path(fw).replace('\\', '/')
	wh := start(suite, ['detect_where'], env_with({
		'FIXTURE_WORK': fw
	})).out
	t.before('a failed case shows the output from its first line', wh, '  [FAIL] detect_where/known_bad/one [v]: exit 0, expected 1',
		'         | CWD ${fw_real}/detect_where-known_bad-one')
	t.before('the output is shown in order', wh, '         | L2', '         | L3')
	t.has('30 lines of the output are shown', wh, '         | L30')
	t.lacks('the 31st line of the output is not shown', wh, 'L31')
	t.check('the scratch folder FIXTURE_WORK names is removed', !os.exists(fw), '${fw} is still there')
	t.check('a removed scratch folder is not reported as left', !wh.contains('could not remove the scratch folder'),
		'the output says it could not be removed')

	// DETECT_V names the compiler: one that is not there builds nothing, and a path is read
	// from the folder the suite starts in.
	nov := start(suite, ['detect_good'], env_with({
		'DETECT_V': '/no/such/v'
	})).out
	t.before('a compiler that is not there fails the detector and is named', nov, '  [FAIL] detect_good [v]: does not compile',
		'         | ${'/no/such/v'.replace('/', os.path_separator)}: no such program')
	os.chdir(os.dir(vexe)) or {
		eprintln('cannot enter the folder of ${vexe}: ${err}')
		exit(2)
	}
	rel := start(suite, ['detect_good'], env_with({
		'DETECT_V': './${os.file_name(vexe)}'
		'PATH':     os.dir(os.find_abs_path_of_executable('git') or { '' })
	})).out
	t.has('a relative DETECT_V is read from the start folder', rel, '=== fixtures: 2 passed, 0 failed, 0 skipped ===')

	quiet := start(suite, ['detect_good', 'detect_noop'], env_with({}))
	t.lacks('without VERBOSE a passing case prints no line', quiet.out, '[ OK ]')
	t.has('without VERBOSE a failing case still prints', quiet.out, '  [FAIL] detect_noop/known_bad/one [v]: exit 0, expected 1')

	// With no compiler the cases are skipped and the detector has no implementation.
	git_dir := os.dir(os.find_abs_path_of_executable('git') or { '' })
	v_name := if is_windows { 'v.exe' } else { 'v' }
	if git_dir == '' || os.is_file('${git_dir}/${v_name}') {
		println('  not run (git lies in a folder that also holds v): a machine with no compiler')
	} else {
		bare := start(suite, ['detect_good'], env_with({
			'PATH': git_dir
		}))
		t.check('with no compiler the run fails', bare.code == 1, 'exit ${bare.code}:\n${bare.out}')
		t.has('with no compiler the detector is skipped by name', bare.out, '  [SKIP] detect_good [v]: no V compiler (set DETECT_V or put v on PATH)')
		t.has('with no compiler the summary counts the skip', bare.out, '=== fixtures: 0 passed, 1 failed, 1 skipped ===')
	}
}

// coverage checks what a run with no arguments says about detectors without a fixture and
// detectors that call git.
fn (mut t T) coverage() {
	dir, suite := t.tree('coverage')
	detector(dir, 'detect_good', flags_bad)
	pair(dir, 'detect_good')
	detector(dir, 'detect_unfixtured', flags_bad)
	detector(dir, 'detect_listed', flags_bad)
	detector(dir, 'detect_git', "module main\n\nimport os\n\nfn main() {\n\tos.execute('git status')\n}\n")
	// The word in a comment, after a slash, or inside another word is no call.
	detector(dir, 'detect_words', 'module main\n\n// git is only named here\nfn main() {\n\tdigit := 1\n\tprintln(digit) // git\n}\n')
	detector(dir, 'detect_aunfixtured', flags_bad)
	detector(dir, 'detect_zgit', "module main\n\nimport os\n\nfn main() {\n\tos.execute('git log')\n}\n")
	// A file named like a fixture folder is no fixture, and one that is no V file no detector.
	put('${dir}/tests/detect_file', 'no folder\n')
	put('${dir}/detectors/detect_readme.md', 'no detector\n')
	put('${dir}/tests/UNFIXTURED.md', '| Detector | Why |\n| --- | --- |\n| `detect_listed.v` | a reason |\n| `detect_git.v` | a reason |\n| `detect_zgit.v` | a reason |\n| `detect_words.v` | a reason |\n')
	ran := start(suite, [], env_with({
		'VERBOSE': '1'
	}))
	o := ran.out
	t.check('a run with coverage failures exits 1', ran.code == 1, 'exit ${ran.code}:\n${o}')
	t.has('a run with no arguments runs the detector cases', o, '  [ OK ] detect_good/known_bad/one [v] (exit 1)')
	t.before('every detector with neither a fixture nor a row fails, in order', o, '  [FAIL] detect_aunfixtured.v: not fixtured and not listed in tests/UNFIXTURED.md',
		'  [FAIL] detect_unfixtured.v: not fixtured and not listed in tests/UNFIXTURED.md')
	t.before('every detector that calls git fails, in order', o, '  [FAIL] detect_git.v: calls git (the runner owns all git access)',
		'  [FAIL] detect_zgit.v: calls git (the runner owns all git access)')
	t.lacks('a file named like a fixture folder is no fixture', o, 'detect_file')
	t.lacks('a file that is no V file is no detector', o, 'detect_readme')
	t.has('a detector with neither a fixture nor a row fails', o, '  [FAIL] detect_unfixtured.v: not fixtured and not listed in tests/UNFIXTURED.md')
	t.lacks('a detector with a row in UNFIXTURED.md is excused', o, 'detect_listed.v:')
	t.lacks('a fixtured detector is covered', o, 'detect_good.v:')
	t.has('a detector that calls git fails', o, '  [FAIL] detect_git.v: calls git (the runner owns all git access)')
	t.lacks('the word in a comment or in another word is no call', o, 'detect_words.v:')
	if is_windows {
		t.has('on Windows the smoke checks are left out and counted', o, '=== fixtures: 2 passed, 5 failed, 1 skipped ===')
		t.has('on Windows the run says the smoke checks are left out', o, '  [SKIP] runner-smoke: not run on Windows (the checks plant shell scripts and use links, a FIFO and file modes)')
		// This tree has no runner, so its Windows checks cannot be built.
		t.has('on Windows runner checks that cannot be built fail', o, '  [FAIL] runner-smoke/windows: could not build the repo, the runner or the stand-in')
	} else {
		t.has('smoke checks whose repos cannot be built fail', o, '  [FAIL] runner-smoke: could not build repo')
	}
	only := start(suite, [], env_with({
		'FIXTURE_SMOKE_ONLY': '1'
	}))
	t.lacks('FIXTURE_SMOKE_ONLY leaves the detector cases out', only.out, 'fixtures: 2 passed')
	t.has('FIXTURE_SMOKE_ONLY keeps the coverage check', only.out, '  [FAIL] detect_unfixtured.v: not fixtured and not listed in tests/UNFIXTURED.md')
}

// missing_rows checks that a platform's smoke checks fail the run when no row of theirs fails and
// the number that passed is not the expected one. A return is planted in a copy of the suite,
// ahead of every row of the group: once alone, and once after 200 rows counted as passed.
fn (mut t T) missing_rows() {
	dir, _ := t.tree('missing')
	for name in ['detect_lenient_parse', 'detect_settings_arm_parity'] {
		os.cp_all('${repo_root}/tests/${name}', '${dir}/tests/${name}', true) or {
			eprintln('cannot copy tests/${name}: ${err}')
			exit(2)
		}
	}
	// The smoke checks build the runner before their rows, so a stub that builds stands for it.
	detector(dir, 'run_detectors', good_file + '\nfn main() {}\n')
	file := '${dir}/tests/run_fixtures.vsh'
	text := os.read_file(file) or {
		eprintln('cannot read ${file}: ${err}')
		exit(2)
	}
		.replace('\r\n', '\n')
	anchor := if is_windows {
		"'could not build the repo, the runner or the stand-in')\n\t\treturn\n\t}\n"
	} else {
		'fn (mut s Suite) runner_cases() {\n'
	}
	found := text.count(anchor)
	t.check('the place for the early return is in the suite once', found == 1, '${found} places')
	// Root has one row fewer on Linux and macOS: see `noread` in runner_cases of the suite.
	wanted := if is_windows {
		11
	} else if os.getuid() == 0 {
		140
	} else {
		153
	}
	skipped := if is_windows { 1 } else { 0 }
	for rows in [0, 200] {
		put(file, text.replace(anchor, anchor +
			'\ts.pass += ${rows}\n\tif s.work.len > 0 {\n\t\treturn\n\t}\n'))
		ran := start(build_suite(dir), [], env_with({
			'FIXTURE_SMOKE_ONLY': '1'
		}))
		t.check('smoke checks with ${rows} rows fail the run', ran.code == 1, 'exit ${ran.code}:\n${ran.out}')
		t.has('smoke checks with ${rows} rows are named with their counts', ran.out, '  [FAIL] runner-smoke/rows: ${rows} rows passed, expected ${wanted}')
		t.has('with ${rows} rows the count is the only failure', ran.out, '=== fixtures: ${rows} passed, 1 failed, ${skipped} skipped ===')
	}
}

// smoke checks what the suite says when the batch runner does not compile, and when there
// is no compiler: both must fail, since a skip would pass having run no smoke check.
// It also counts the rows of env_names, which a run of the suite does not count itself, and
// checks that they come after the smoke checks.
fn (mut t T) smoke() {
	if is_windows {
		println('  not run on Windows: the smoke checks with a runner that does not compile, and with no compiler')
		return
	}
	dir, suite := t.tree('smoke')
	for name in ['detect_lenient_parse', 'detect_settings_arm_parity'] {
		os.cp_all('${repo_root}/tests/${name}', '${dir}/tests/${name}', true) or {
			eprintln('cannot copy tests/${name}: ${err}')
			exit(2)
		}
	}
	put('${dir}/detectors/run_detectors.v', 'module main\n\nfn main() {\n\tno_such_function()\n}\n')
	env := {
		'FIXTURE_SMOKE_ONLY': '1'
	}
	broken := start(suite, [], env_with(env))
	t.check('a runner that does not compile fails the run', broken.code == 1, 'exit ${broken.code}:\n${broken.out}')
	t.has('a runner that does not compile is named', broken.out, '  [FAIL] runner-smoke/v: detectors/run_detectors.v did not compile')
	t.has('a runner that does not compile is a failure, not a skip', broken.out, '=== fixtures: 0 passed, 1 failed, 0 skipped ===')
	// Stand-ins for the runner. The first prints two lines the checks look for and exits 0,
	// builds nothing and logs nothing: a check passes only with the right exit code as well.
	loud := {
		'FIXTURE_SMOKE_ONLY': '1'
		'VERBOSE':            '1'
	}
	put('${dir}/detectors/run_detectors.v', "module main\n\nfn main() {\n\tprintln('  [FLAG] detect_lenient_parse')\n\tprintln('=== run_detectors: 1 target file(s) @ master ===')\n}\n")
	zero := start(suite, [], env_with(loud))
	t.has('the right line with the wrong exit code fails a smoke check', zero.out, r'  [FAIL] runner-smoke/v/no-arg-flags-changed-file: exit 0, expected 1 and /FLAG\] detect_lenient_parse/')
	t.has('the right line with the right exit code passes a smoke check', zero.out, '  [ OK ] runner-smoke/v/at-master-passes (exit 0)')
	t.has('a cache with no detector build fails its count', zero.out, '  [FAIL] runner-smoke/v/cold-cache-holds-one-detector: 0 detector builds, expected 1')
	t.has('a compiler log that differs fails its comparison', zero.out, "  [FAIL] runner-smoke/v/the-named-compiler-built: got '', wanted 'named detect_lenient_parse;'")
	t.lacks('a group with a failed row is not counted', zero.out, 'runner-smoke/rows')
	// The suite counts no passing row of env_names, so only this sees that each of them ran.
	rows := zero.out.split_into_lines().filter(it.starts_with('  [ OK ] env-names/')).len
	t.check('every row of env_names runs and passes', rows == 21, '${rows} rows, expected 21:\n${zero.out}')
	// It sets and unsets variables, so it must not run ahead of the smoke checks.
	t.before('env_names runs after the smoke checks', zero.out, '  [ OK ] runner-smoke/v/at-master-passes (exit 0)',
		'  [ OK ] env-names/any-case/git-dir-is-removed')
	// The second prints nothing, exits 1 and leaves a folder in its temp folder.
	put('${dir}/detectors/run_detectors.v', "module main\n\nimport os\n\nfn main() {\n\ttmp := os.getenv('TMPDIR')\n\tif os.is_abs_path(tmp) {\n\t\tos.mkdir(os.join_path(tmp, 'run_detectors_left')) or {}\n\t}\n\texit(1)\n}\n")
	one := start(suite, [], env_with(loud))
	t.has('the right exit code without the line fails a smoke check', one.out, r'  [FAIL] runner-smoke/v/no-arg-flags-changed-file: exit 1, expected 1 and /FLAG\] detect_lenient_parse/')
	t.has('a per-run folder left behind fails its count', one.out, '  [FAIL] runner-smoke/v/per-run-folders-are-removed: 1 left in the temp dir')
	// Root has one check fewer: it reads a compiler that has no read permission.
	kinds := if os.getuid() == 0 { 4 } else { 5 }
	seen := one.out.split_into_lines().filter(it.starts_with('  [FAIL] runner-smoke/v/unreadable-compiler-ends-the-run: ')).len
	t.check('every kind of unreadable compiler is run', seen == kinds, '${seen} runs, expected ${kinds}')
	git_dir := os.dir(os.find_abs_path_of_executable('git') or { '' })
	if git_dir == '' || os.is_file('${git_dir}/v') {
		println('  not run (git lies in a folder that also holds v): the smoke checks with no compiler')
		return
	}
	bare := start(suite, [], env_with({
		'FIXTURE_SMOKE_ONLY': '1'
		'PATH':               git_dir
	}))
	t.check('with no compiler the smoke checks fail the run', bare.code == 1, 'exit ${bare.code}:\n${bare.out}')
	t.has('with no compiler the smoke checks say so', bare.out, '  [FAIL] runner-smoke/v: no V compiler (set DETECT_V or put v on PATH)')
}

mut t := T{
	work: os.join_path(os.temp_dir(), 'run_fixtures_cases.${os.getpid()}_${time.now().unix_micro()}').replace('\\',
		'/')
}
os.mkdir(t.work, mode: 0o700) or {
	eprintln('cannot make the scratch folder ${t.work}: ${err}')
	exit(2)
}
t.verdicts()
if t.fails == 0 {
	t.coverage()
	t.smoke()
	t.missing_rows()
	t.env_names()
}
os.rmdir_all(t.work) or {}
println('=== fixture_suite: ${t.n - t.fails} passed, ${t.fails} failed ===')
exit(if t.fails > 0 { 1 } else { 0 })
