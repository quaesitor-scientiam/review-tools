#!/usr/bin/env -S v

// Self-test of probes/vprobe.v. Each case states what the probe must print for an input whose
// right answer is known. A probe that gives the wrong verdict, or that ends "nothing flagged"
// for something it did not run, fails here.
//
// Usage: v tests/vprobe/run.vsh [path/to/v]
//        v tests/vprobe/run.vsh --root <account> [path/to/v]      (as root, Linux or WSL)
// The V compiler that builds the probe is the argument, else $DETECT_V, else `v` on PATH.
//
// The programs the specs name are shell scripts, as vprobe runs every spec command through a
// shell: they are copied from tests/vprobe/data/, with `@src@`, `@m@` and `@nap@` replaced. So
// on Linux and macOS the run needs `sh`, `timeout`, `pgrep`, `pkill`, and `ls`, `find`, `grep`
// and `sleep` for those scripts. The faults cases run on Linux only and need `cc`, which builds
// their program and the probe's shim. On Windows only the cases that start no shell run, and the
// run says which were left out.
//
// --root runs a matrix spec in root mode, with an ordinary account as the spec's "user". It
// checks what only root mode does: the account's ids as read with `id`, the commands run as that
// account through `setpriv`, the tree and the objects handed to it with `chown`, and the objects
// of the other account and of root, which only root can place. The other cases cannot run as
// root, since their specs have no "user". The account owns the tree in the run and must not be
// root.
//
// The first cases are controls: of the runner (a program that is not there, one that outlasts
// its limit), then a probe run that must end clean and one that must flag. When one is wrong
// the run stops. Exit: 0 all checks passed, 1 a check failed, 2 the run could not
// start.
import os
import time
import rand
import regex.pcre

const here = os.real_path(@DIR).replace('\\', '/')
const repo = os.dir(os.dir(here))
const is_windows = os.user_os() == 'windows'
const probe_limit = 900 * time.second
const work_name = r'/vprobe_[0-9]+_[0-9a-f]{16}$'

struct Ran {
	rc  int
	out string
}

struct T {
mut:
	tmp   string
	vexe  string
	probe string
	short string
	cases int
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

// env_with is this run's environment with `extra` set in it.
fn env_with(extra map[string]string) map[string]string {
	mut env := os.environ()
	for name, value in extra {
		env[name] = value
	}
	return env
}

// run starts `cmd` in `dir` with `env` and returns its exit code and its stdout followed by
// its stderr. A program still running after `limit` is ended and its code is then 124. A
// program that is not there gives 127.
fn run(dir string, cmd []string, env map[string]string, limit time.Duration) Ran {
	// A bare name is looked up on PATH; a path is taken as it is given.
	exe := os.find_abs_path_of_executable(cmd[0]) or { '' }
	if !os.is_file(exe) {
		return Ran{127, '${cmd[0]}: no such program'}
	}
	mut p := os.new_process(exe)
	p.set_args(cmd[1..].clone())
	p.set_work_folder(dir)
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
	// Only then: on Windows, ending a program that has just ended can change its exit code.
	if late {
		p.signal_kill()
	}
	out := out_reader.wait()
	errs := err_reader.wait()
	p.wait()
	code := if late { 124 } else { p.code }
	p.close()
	return Ran{code, out + errs}
}

// found says whether `re` matches somewhere in `line`.
fn found(re &pcre.Regex, line string) bool {
	re.find(line) or { return false }
	return true
}

// matching gives the lines of `text` that `pattern` matches somewhere. It fails for a pattern
// that does not compile.
fn matching(pattern string, text string) ![]string {
	re := pcre.compile(pattern) or { return error('the pattern does not compile: ${err.msg()}') }
	return text.split_into_lines().filter(found(re, it))
}

// show prints the first `n` of `lines` under a failed check.
fn show(lines []string, n int) {
	for line in lines#[..n] {
		println('    | ${line}')
	}
}

// listing gives the names in `dir`, one per line, and nothing for a folder that is empty or
// not there.
fn listing(dir string) string {
	return (os.ls(dir) or { []string{} }).join('\n')
}

// text_of gives the content of `file`, and nothing for a file that cannot be read.
fn text_of(file string) string {
	return os.read_file(file) or { '' }
}

// mutant is one mutant of a mutate spec: on line 1 of `src`, `find` becomes `replace`.
fn mutant(src string, find string, replace string, note string) string {
	return '{"file": "${src}", "line": 1, "find": "${find}", "replace": "${replace}", "note": "${note}"}'
}

// stop ends a run that cannot go on: it removes the scratch folder and exits 2.
fn (t &T) stop(why string) {
	println(why)
	os.rmdir_all(t.tmp) or {}
	exit(2)
}

// put writes `text` to `path`, making its folder, or stops the run.
fn (t &T) put(path string, text string) {
	os.mkdir_all(os.dir(path)) or { t.stop('cannot make the folder of ${path}') }
	os.write_file(path, text) or { t.stop('cannot write ${path}') }
}

// plant copies tests/vprobe/data/<name>.in to `dest` with every key of `vars` replaced by its
// value, or stops the run.
fn (t &T) plant(name string, dest string, vars map[string]string) {
	mut text := os.read_file('${here}/data/${name}.in') or {
		t.stop('cannot read ${here}/data/${name}.in')
		return
	}
	text = text.replace('\r\n', '\n')
	for key, value in vars {
		text = text.replace(key, value)
	}
	t.put(dest, text)
}

// plant_readable plants <name> in `dir` and lets every account read it, or stops the run.
fn (t &T) plant_readable(name string, dir string) {
	t.plant(name, '${dir}/${name}', {})
	os.chmod('${dir}/${name}', 0o644) or { t.stop('cannot chmod ${dir}/${name}') }
}

// fail counts a failed check and prints what it saw.
fn (mut t T) fail(name string, what string) {
	println('FAIL ${name}: ${what}')
	t.fails++
}

// expect_exit passes when the run ended with the exit code `want`.
fn (mut t T) expect_exit(name string, want int, ran Ran) {
	t.cases++
	if ran.rc != want {
		t.fail(name, 'exit ${ran.rc}, wanted ${want}')
		show(ran.out.split_into_lines(), 12)
	}
}

// has passes when `pattern` matches some line of `text`.
fn (mut t T) has(name string, text string, pattern string) {
	t.cases++
	hits := matching(pattern, text) or {
		t.fail(name, '${err.msg()}: ${pattern}')
		return
	}
	if hits.len == 0 {
		t.fail(name, 'no line matches: ${pattern}')
		show(text.split_into_lines(), 12)
	}
}

// lacks passes when `pattern` matches no line of `text`.
fn (mut t T) lacks(name string, text string, pattern string) {
	t.cases++
	hits := matching(pattern, text) or {
		t.fail(name, '${err.msg()}: ${pattern}')
		return
	}
	if hits.len > 0 {
		t.fail(name, 'a line matches: ${pattern}')
		show(hits, 4)
	}
}

// before passes when a line matching `first` comes before every line matching `second`, and
// both match some line.
fn (mut t T) before(name string, text string, first string, second string) {
	t.cases++
	lines := text.split_into_lines()
	a := lines.filter((matching(first, it) or { []string{} }).len > 0)
	b := lines.filter((matching(second, it) or { []string{} }).len > 0)
	if a.len == 0 || b.len == 0 || lines.index(a[0]) > lines.index(b[0]) {
		t.fail(name, '${first} does not come before ${second}')
		show(lines, 12)
	}
}

// once passes when `pattern` matches exactly one line of `text`.
fn (mut t T) once(name string, text string, pattern string) {
	t.cases++
	hits := matching(pattern, text) or {
		t.fail(name, '${err.msg()}: ${pattern}')
		return
	}
	if hits.len != 1 {
		t.fail(name, '${hits.len} lines match, wanted one: ${pattern}')
		show(hits, 4)
	}
}

// same_file passes when `file` holds `want`, the newlines at its end apart.
fn (mut t T) same_file(name string, file string, want string) {
	t.cases++
	if text_of(file).trim_right('\n') != want {
		t.fail(name, '${file} was not restored')
	}
}

// probe runs the built probe with `args`.
fn (t &T) probe(args []string) Ran {
	mut cmd := [t.probe]
	cmd << args
	return run(t.tmp, cmd, env_with({}), probe_limit)
}

// spec writes the spec `text` to `path` and runs the probe's `command` on it.
fn (t &T) spec(command string, path string, text string) Ran {
	t.put(path, text + '\n')
	return t.probe([command, path])
}

// build compiles `source` to `out` with the run's compiler and says whether that worked. It
// prints the first lines of the build that name an error.
fn (t &T) build(source string, out string) bool {
	built := run(repo, [t.vexe, '-w', '-o', out, source], env_with({}), probe_limit)
	show(built.out.split_into_lines().filter(it.contains('error')), 3)
	return built.rc == 0
}

// sibling_files writes the three sources of the siblings cases. Two functions meet the same
// condition; only one of them gained the ownership check. In the base neither function has the
// check, and wipe_two does not open at all yet. In the fixed one the sibling has the check too.
fn (t &T) sibling_files() {
	s := t.tmp + '/s'
	t.plant('sib.v', s + '/sib.v', {})
	t.plant('sib_base.v', s + '/sib_base.v', {})
	fixed := text_of(s + '/sib.v').split_into_lines().map(if it == '\t\treturn false' {
		'\t\treturn is_ours(path)'
	} else {
		it
	})
	t.put(s + '/sib_fixed.v', fixed.join('\n') + '\n')
}

// controls runs one probe that must end clean and one that must flag, and stops the run when
// either is wrong: no other case means anything then.
fn (mut t T) controls() {
	// The runner first: a program that is not there, one that runs, a finished run leaves nothing
	// open (counted where /proc/self/fd is; elsewhere both counts are 0), and a program built
	// here that sleeps 20 s is ended at a limit of 1 s.
	env := env_with({})
	t.expect_exit('control-missing', 127, run(t.tmp, ['vprobe-selftest-no-such-program'],
		env, probe_limit))
	t.expect_exit('control-runs', 0, run(t.tmp, [t.vexe, 'version'], env, probe_limit))
	held := listing('/proc/self/fd').count('\n')
	run(t.tmp, [t.vexe, 'version'], env, probe_limit)
	t.cases++
	if listing('/proc/self/fd').count('\n') != held {
		t.fail('control-open', 'a finished run left something open')
	}
	nap := t.tmp + '/nap' + os.file_ext(t.probe)
	t.put(t.tmp + '/nap.v', 'import time\n\ntime.sleep(20 * time.second)\n')
	t.build(t.tmp + '/nap.v', nap)
	t.expect_exit('control-limit', 124, run(t.tmp, [nap], env, time.second))
	s := t.tmp + '/s'
	clean := t.spec('siblings', s + '/control_clean.json', '{"source": "${s}/sib_fixed.v", "changed_from": "${s}/sib_base.v", "markers": ["== gone_code"]}')
	t.expect_exit('control-clean', 0, clean)
	t.has('control-clean', clean.out, '^0 rows')
	flagged := t.spec('siblings', s + '/control_flagged.json', '{"source": "${s}/sib.v", "changed_from": "${s}/sib_base.v", "markers": ["== gone_code"]}')
	t.expect_exit('control-flagged', 1, flagged)
	t.has('control-flagged', flagged.out, r'NOT in wipe_two$')
	if t.fails > 0 {
		println('a control failed; no other case means anything')
		os.rmdir_all(t.tmp) or {}
		exit(1)
	}
}

// mutate_cases runs the mutate cases whose tests are shell scripts.
fn (mut t T) mutate_cases() {
	m := t.tmp + '/m'
	src := m + '/dummy.txt'
	vars := {
		'@src@': src
		'@m@':   m
	}
	abc := '[' + [mutant(src, 'a', 'b', 'really fails'), mutant(src, 'a', 'aa', 'still passes'),
		mutant(src, 'zzz', 'y', 'text not on the line')].join(',\n  ') + ']'
	// A failure inside a helper function is a kill, named by that function.
	t.plant('helper.sh', m + '/helper.sh', vars)
	t.put(src, 'a\n')
	mut r := t.spec('mutate', m + '/helper.json', '{"test": "sh ${m}/helper.sh", "mutants": ${abc}}')
	t.expect_exit('helper', 1, r)
	t.has('helper', r.out, r'really fails\) \| KILLED by check_helper')
	t.has('helper', r.out, r'still passes\) \| \*\*SURVIVED\*\*')
	t.has('helper', r.out, 'INVALID: the text occurs 0 times')
	t.has('helper', r.out, '^1 could not be tested')
	t.same_file('helper', src, 'a')

	// A test that fails in only some runs of the same code shows no kill. Here it fails in one of a
	// mutant's two runs, so FLAKY is not printed (no unmutated run changed): that mutant reads
	// UNSTABLE.
	t.plant('flaky.sh', m + '/flaky.sh', vars)
	t.put(src, 'a\n')
	os.rm(m + '/count') or {}
	flaky := [mutant(src, 'a', 'aa', 'passes one'), mutant(src, 'a', 'ab', 'passes two'),
		mutant(src, 'a', 'b', 'really fails'), mutant(src, 'a', 'ac', 'passes three')].join(',\n  ')
	r = t.spec('mutate', m + '/flaky.json', '{"test": "sh ${m}/flaky.sh", "control_may_fail": true, "mutants": [${flaky}]}')
	t.expect_exit('flaky', 1, r)
	t.lacks('flaky', r.out, '^FLAKY')
	t.has('flaky', r.out, r'^Failed in one of the two runs with a mutant.*: #1 test_flaky; #3 test_flaky$')
	t.has('flaky', r.out, r'passes one\) \| UNSTABLE: test_flaky failed in one of two runs \|$')
	t.has('flaky', r.out, r'really fails\) \| KILLED by test_real')
	t.lacks('flaky', r.out, 'KILLED by test_flaky')
	t.has('flaky', r.out, '^2 survived')
	t.has('flaky', r.out, '^1 are UNSTABLE')
	t.same_file('flaky', src, 'a')

	// A test that fails whenever the file is edited shows no kill.
	t.plant('edit.sh', m + '/edit.sh', vars)
	t.put(src, 'a\n')
	edit := [mutant(src, 'a', 'aa', 'only the source test fails'),
		mutant(src, 'a', 'b', 'really fails')].join(',\n  ')
	r = t.spec('mutate', m + '/edit.json', '{"test": "sh ${m}/edit.sh", "mutants": [${edit}]}')
	t.expect_exit('edit', 1, r)
	t.has('edit', r.out, '^Failing whenever the file is edited.*test_hashes_source')
	t.has('edit', r.out, r'only the source test fails\) \| \*\*SURVIVED\*\*')
	t.has('edit', r.out, r'really fails\) \| KILLED by test_real')

	// A hang and a crash are kills, also when a test that was already red printed its name
	// first.
	t.plant('hang.sh', m + '/hang.sh', vars)
	t.put(src, 'a\n')
	hang := [mutant(src, 'a', 'b', 'times out'), mutant(src, 'a', 'c', 'panics'),
		mutant(src, 'a', 'aa', 'only the red test')].join(',\n  ')
	r = t.spec('mutate', m + '/hang.json', '{"test": "sh ${m}/hang.sh", "control_may_fail": true, "mutants": [${hang}]}')
	t.expect_exit('hang', 1, r)
	t.has('hang', r.out, r'times out\) \| KILLED \(exit 124')
	t.has('hang', r.out, r'panics\) \| KILLED \(the tests crashed: V panic')
	t.has('hang', r.out, r'only the red test\) \| \*\*SURVIVED\*\*')

	// A test that never ends is ended at the limit (3 s here), with the process it started, and
	// is a kill. The limit of 120 s on the probe keeps one without its own limit from hanging
	// the self-test.
	nap := 70000 + os.getpid() % 10000
	t.plant('endless.sh', m + '/endless.sh', {
		'@src@': src
		'@nap@': nap.str()
	})
	t.put(src, 'a\n')
	t.put(m + '/endless.json', '{"test": "sh ${m}/endless.sh", "mutants": [${mutant(src, 'a', 'zz', 'never ends')}]}\n')
	watch := time.new_stopwatch()
	r = run(t.tmp, [t.short, 'mutate', m + '/endless.json'], env_with({}), 120 * time.second)
	took := int(watch.elapsed().seconds())
	t.expect_exit('endless', 0, r)
	t.has('endless', r.out, r'never ends\) \| KILLED \(exit 124')
	t.cases++
	if took >= 30 {
		t.fail('endless', 'took ${took} s with a 3 s limit')
	}
	t.cases++
	asleep := '^sleep ${nap}' + r'$'
	pgrep_rc := run(t.tmp, ['pgrep', '-f', asleep], env_with({}), 30 * time.second).rc
	if pgrep_rc == 0 {
		t.fail('endless', 'sleep ${nap}, started by the test, is still running')
		run(t.tmp, ['pkill', '-f', asleep], env_with({}), 30 * time.second)
	} else if pgrep_rc != 1 {
		t.fail('endless', 'pgrep ended with ${pgrep_rc}, so nothing says whether sleep ${nap} still runs')
	}
	t.same_file('endless', src, 'a')
	// A probe that was itself stopped leaves the file mutated and its backup: undo both, so the
	// cases below do not fail for that.
	t.put(src, 'a\n')
	os.rm(src + '.vprobe-orig') or {}

	// When the unmutated tests reach the time limit too, a mutant that reaches it is untested,
	// not a kill (rev 119), also when it failed a test first: the unmutated runs ended at the
	// limit may never have got to that test. Here every run from the third on stands for a slow
	// one that the limit ends, as four specs side by side on a slow filesystem did on
	// vlang/v#31848: the two first unmutated runs fail the red test only, the null mutant, all
	// five mutants and the control after the fourth end at the limit, and the first mutant
	// fails `test_late` before it does (its letter `z` is one that the null mutant's comment
	// does not hold). The limit ends a run with exit 124 (SIGTERM, or the Windows job), or 137
	// when SIGKILL follows: the case runs once with each.
	t.plant('slow.sh', m + '/slow.sh', vars)
	slow := [mutant(src, 'a', 'z', 'slow one'), mutant(src, 'a', 'c', 'slow two'),
		mutant(src, 'a', 'd', 'slow three'), mutant(src, 'a', 'e', 'slow four'),
		mutant(src, 'a', 'f', 'slow five')].join(',\n  ')
	for code in ['124', '137'] {
		os.rm(m + '/slowcount') or {}
		r = t.spec('mutate', m + '/slow.json', '{"test": "sh ${m}/slow.sh ${code}", "control_may_fail": true, "mutants": [${slow}]}')
		name := 'slow ${code}'
		t.expect_exit(name, 1, r)
		t.has(name, r.out, '^TIME LIMIT: an unmutated run of the tests reached')
		t.has(name, r.out, r'slow one\) \| TIMEOUT, not a kill')
		t.has(name, r.out, r'slow five\) \| TIMEOUT, not a kill')
		t.lacks(name, r.out, r'KILLED \(exit 1(24|37)')
		t.lacks(name, r.out, 'KILLED by test_late')
		t.has(name, r.out, '^5 could not be tested')
		t.same_file(name, src, 'a')
	}

	// Mutants that could not be applied are not a clean result: a line past the end, line 0, and
	// a file that is not there (whose null mutant is not run either). Each counts once.
	r = t.spec('mutate', m + '/invalid.json', '{"test": "true", "mutants": [{"file": "${src}", "line": 9, "find": "a", "replace": "b"},
  {"file": "${src}", "line": 0, "find": "a", "replace": "b"}, {"file": "${m}/nofile.txt", "line": 1, "find": "a", "replace": "b"}]}')
	t.expect_exit('invalid', 1, r)
	t.has('invalid', r.out, '^3 could not be tested')
	t.has('invalid', r.out, r'^\| 2 \| .*dummy.txt:0 .* INVALID: no such line \|')
	t.has('invalid', r.out, r'^\| 3 \| .*nofile.txt:1 .* INVALID: cannot read the file \|')
	t.has('invalid', r.out, r'^\[3/3\] ')
	t.lacks('invalid', r.out, r'^\[4/3\] ')
}

// gap_cases runs the cases written for the planted bugs the cases above let through: what the
// digest counts, the paths of the tree and its files spelled another way, the checks before any
// copy is made, the null mutant of each file, unmutated runs that fail, the verdicts a mutant's
// tests can give, the unmutated run every fourth mutant (or as `control_every` says), the journal
// giving the same report, the progress line, and the work folder.
fn (mut t T) gap_cases() {
	m := t.tmp + '/gm'
	vars := {
		'@m@': m
	}
	t.plant('plain.sh', m + '/plain.sh', vars)
	plain := 'sh ${m}/plain.sh'

	// The digest: `.git` and what a link points to do not count; a file in a folder and the
	// first and last file of the tree do. A resume keeps the journal for the next one.
	gd := m + '/gd'
	t.put(gd + '/src.txt', 'a\n')
	t.put(gd + '/.git/HEAD', 'one\n')
	t.put(gd + '/sub/zz.txt', 'z1\n')
	t.put(m + '/outside.txt', 'o1\n')
	os.symlink(m + '/outside.txt', gd + '/lnk') or { t.stop('cannot make the link ${gd}/lnk') }
	gspec := '{"tree": "${gd}", "jobs": 1, "test": "${plain}", "mutants": [${mutant(gd + '/src.txt', 'a', 'b', 'gd')}]}'
	mut r := t.spec('mutate', m + '/gd.json', gspec)
	t.expect_exit('digest', 0, r)
	t.has('digest', r.out, r'gd\) \| KILLED by test_real')
	t.put(gd + '/.git/HEAD', 'two\n')
	t.put(m + '/outside.txt', 'o2\n')
	r = t.spec('mutate', m + '/gd.json', gspec)
	t.has('digest, .git and link target', r.out, '^Resumed 1 of 1 mutants')
	r = t.spec('mutate', m + '/gd.json', gspec)
	t.has('digest, resumed twice', r.out, '^Resumed 1 of 1 mutants')
	t.put(gd + '/sub/zz.txt', 'z2\n')
	r = t.spec('mutate', m + '/gd.json', gspec)
	t.has('digest, file in a folder', r.out, '^The journal is for another tree or spec')
	t.put(gd + '/src.txt', 'a\nb\n')
	r = t.spec('mutate', m + '/gd.json', gspec)
	t.has('digest, first file', r.out, '^The journal is for another tree or spec')

	// The tree and its files reached through a link, or with a slash at the end, are the same
	// tree and files. The link's name is longer than the tree's, so that a path cut at the
	// length of the tree's path is a wrong path.
	os.symlink(gd, m + '/gd_longer_link') or { t.stop('cannot make the link ${m}/gd_longer_link') }
	r = t.spec('mutate', m + '/vialink.json', '{"tree": "${gd}", "jobs": 1, "test": "${plain}", "mutants": [${mutant(m +
		'/gd_longer_link/src.txt', 'a', 'b', 'via link')}]}')
	t.expect_exit('file through a link', 0, r)
	t.has('file through a link', r.out, r'via link\) \| KILLED by test_real')
	r = t.spec('mutate', m + '/treelink.json', '{"tree": "${m}/gd_longer_link/", "jobs": 1, "test": "${plain}", "mutants": [${mutant(gd +
		'/src.txt', 'a', 'b', 'tree link')}]}')
	t.expect_exit('tree through a link', 0, r)
	t.has('tree through a link', r.out, r'tree link\) \| KILLED by test_real')

	// Refused before any copy: a mutant file outside the tree or not there, a build that names
	// the tree, a command that ends with the tree's path, a work folder that is the tree or holds
	// it, and one that was already there (which stays). The file outside the tree is the second
	// of two.
	r = t.spec('mutate', m + '/outfile.json', '{"tree": "${gd}", "test": "${plain}", "mutants": [${mutant(gd +
		'/src.txt', 'a', 'b', 'inside')}, ${mutant(m + '/outside.txt', 'o', 'p', 'outside')}]}')
	t.expect_exit('file outside the tree', 2, r)
	t.has('file outside the tree', r.out, 'is not a file in the tree')
	r = t.spec('mutate', m + '/outfirst.json', '{"tree": "${gd}", "test": "${plain}", "mutants": [${mutant(m +
		'/outside.txt', 'o', 'p', 'outside')}, ${mutant(gd + '/src.txt', 'a', 'b', 'inside')}]}')
	t.expect_exit('file outside the tree, first', 2, r)
	t.has('file outside the tree, first', r.out, 'is not a file in the tree')
	r = t.spec('mutate', m + '/nofile.json', '{"tree": "${gd}", "test": "${plain}", "mutants": [${mutant(gd +
		'/nope.txt', 'a', 'b', 'no file')}]}')
	t.expect_exit('file not there', 2, r)
	t.has('file not there', r.out, 'is not a file in the tree')
	r = t.spec('mutate', m + '/build.json', '{"tree": "${gd}", "test": "${plain}", "build": "ls ${gd} > /dev/null", "mutants": [${mutant(gd +
		'/src.txt', 'a', 'b', 'x')}]}')
	t.expect_exit('build names the tree', 2, r)
	t.has('build names the tree', r.out, 'names the tree')
	r = t.spec('mutate', m + '/endpath.json', '{"tree": "${gd}", "test": "${plain} ${gd}", "mutants": [${mutant(gd +
		'/src.txt', 'a', 'b', 'x')}]}')
	t.expect_exit('command ends with the tree', 2, r)
	t.has('command ends with the tree', r.out, 'names the tree')
	r = t.spec('mutate', m + '/same.json', '{"tree": "${gd}", "work": "${gd}", "test": "${plain}", "mutants": [${mutant(gd +
		'/src.txt', 'a', 'b', 'x')}]}')
	t.expect_exit('work is the tree', 2, r)
	t.has('work is the tree', r.out, 'hold one another')
	r = t.spec('mutate', m + '/holds.json', '{"tree": "${gd}", "work": "${m}", "test": "${plain}", "mutants": [${mutant(gd +
		'/src.txt', 'a', 'b', 'x')}]}')
	t.expect_exit('work holds the tree', 2, r)
	t.has('work holds the tree', r.out, 'hold one another')
	os.mkdir_all(gd + '/keepw') or { t.stop('cannot make ${gd}/keepw') }
	r = t.spec('mutate', m + '/keep.json', '{"tree": "${gd}", "work": "${gd}/keepw", "test": "${plain}", "mutants": [${mutant(gd +
		'/src.txt', 'a', 'b', 'x')}]}')
	t.expect_exit('existing work inside', 2, r)
	t.has('existing work inside', r.out, 'hold one another')
	t.cases++
	if !os.is_dir(gd + '/keepw') {
		t.fail('existing work inside', 'the work folder that was already there was removed')
	}
	os.rmdir_all(gd + '/keepw') or {}
	// Copies need a tree; a command that names a longer name the tree's path starts is not the tree.
	r = t.spec('mutate', m + '/jobsnotree.json', '{"jobs": 2, "test": "${plain}", "mutants": [${mutant(gd +
		'/src.txt', 'a', 'b', 'x')}]}')
	t.expect_exit('jobs without a tree', 2, r)
	t.has('jobs without a tree', r.out, '"jobs" needs "tree"')
	r = t.spec('mutate', m + '/longer.json', '{"tree": "${gd}", "jobs": 1, "test": "${plain} ${os.real_path(gd)}2/x","mutants": [${mutant(gd +
		'/src.txt', 'a', 'b', 'longer')}]}')
	t.expect_exit('a longer name', 0, r)
	t.has('a longer name', r.out, r'longer\) \| KILLED by test_real')

	// With no "jobs", four copies.
	dj := m + '/dj'
	t.put(dj + '/src.txt', 'a\n')
	os.rm(m + '/pwds') or {}
	r = t.spec('mutate', m + '/dj.json', '{"tree": "${dj}", "work": "${m}/djw", "test": "${plain}", "mutants": [${mutant(dj +
		'/src.txt', 'a', 'b', 'four')}]}')
	t.expect_exit('four copies', 0, r)
	t.has('four copies', text_of(m + '/pwds'), '/djw/copy_4$')
	t.lacks('four copies', text_of(m + '/pwds'), '/djw/copy_5$')
	// The folder a progress line names is the copy the mutant ran in, `copy_<n>`: the test names
	// the copy it fails in.
	t.plant('incopy.sh', m + '/incopy.sh', {})
	fc := m + '/fc'
	t.put(fc + '/src.txt', 'a\n')
	mut fcm := []string{}
	for c in ['b', 'c', 'd', 'e', 'f', 'g'] {
		fcm << mutant(fc + '/src.txt', 'a', c, 'to ${c}')
	}
	r = t.spec('mutate', m + '/fc.json', '{"tree": "${fc}", "jobs": 3, "work": "${m}/fcw", "test": "sh ${m}/incopy.sh", "mutants": [${fcm.join(',')}]}')
	t.expect_exit('progress copy', 0, r)
	mut named := 0
	for line in r.out.split_into_lines() {
		if !line.contains('failing: test_in_copy_') {
			continue
		}
		named++
		ran_in := line.all_after('test_in_copy_').all_before(' ').all_before(',')
		folder := line.all_after_last(', folder ').all_before(')')
		if ran_in != folder {
			t.fail('progress copy', 'the line names folder ${folder}, the test ran in copy_${ran_in}: ${line}')
		}
	}
	t.cases++
	if named != 6 {
		t.fail('progress copy', '${named} progress lines name a copy, wanted 6')
	}

	// In place, a backup left by an earlier run stops the run, whichever file it is of.
	ip := m + '/ip'
	for f in ['f1', 'f2', 'f3'] {
		t.put('${ip}/${f}.txt', 'a\n')
	}
	t.put(ip + '/f2.txt.vprobe-orig', 'a\n')
	three := ['f1', 'f2', 'f3'].map(mutant('${ip}/${it}.txt', 'a', 'b', it)).join(',\n  ')
	r = t.spec('mutate', m + '/backup.json', '{"test": "true", "mutants": [${three}]}')
	t.expect_exit('backup of the second file', 2, r)
	t.has('backup of the second file', r.out, r'f2.txt.vprobe-orig exists')

	// A null mutant for each file: a test that fails whenever either file is edited.
	nt := m + '/nt'
	t.put(nt + '/f1.txt', 'a\n')
	t.put(nt + '/f2.txt', 'x\n')
	t.plant('nulls.sh', m + '/nulls.sh', vars)
	two := [mutant(nt + '/f1.txt', 'a', 'b', 'f1 fails'),
		mutant(nt + '/f2.txt', 'x', 'xx', 'f2 edited')].join(',\n  ')
	r = t.spec('mutate', m + '/nulls.json', '{"tree": "${nt}", "jobs": 1, "test": "sh ${m}/nulls.sh", "mutants": [${two}]}')
	t.expect_exit('null per file', 1, r)
	t.has('null per file', r.out, '^Failing whenever the file is edited.*test_hashes_f1')
	t.has('null per file', r.out, '^Failing whenever the file is edited.*test_hashes_f2')
	t.has('null per file', r.out, r'f1 fails\) \| KILLED by test_real')
	t.has('null per file', r.out, r'f2 edited\) \| \*\*SURVIVED\*\*')

	// Unmutated runs that fail two names and crash: a mutant that does the same shows no kill.
	src := m + '/r2.txt'
	t.put(src, 'a\n')
	t.plant('red2.sh', m + '/red2.sh', {
		'@src@': src
	})
	red := [mutant(src, 'a', 'aa', 'as red'), mutant(src, 'a', 'b', 'redder')].join(',\n  ')
	r = t.spec('mutate', m + '/red2.json', '{"test": "sh ${m}/red2.sh", "control_may_fail": true, "mutants": [${red}]}')
	t.expect_exit('red names', 1, r)
	t.has('red names', r.out, r'as red\) \| \*\*SURVIVED\*\*')
	t.has('red names', r.out, r'redder\) \| KILLED by test_real \|')
	// Both red names count as failing without a mutant, not only one of them.
	t.has('red names', r.out, '^Failing without a mutant.*test_red1')
	t.has('red names', r.out, '^Failing without a mutant.*test_red2')
	t.lacks('red names', r.out, '^Failing whenever the file is edited')

	// What a mutant's tests can give, in place with a build: a build that fails (its first line),
	// a compile error, an error line beside a named failure, an error line in a passing run, a
	// failure with no name (its first line), a timeout with a name (not run again), and a name
	// that fails only in the first run, the second failing with no name. The build that fails
	// is not followed by the tests, and the last build is of the restored source.
	csrc := m + '/cases.txt'
	t.put(csrc, 'a\n')
	cvars := {
		'@src@': csrc
		'@m@':   m
	}
	t.plant('cases.sh', m + '/cases.sh', cvars)
	t.plant('bfail.sh', m + '/bfail.sh', cvars)
	cm := ['b', 'c', 'd', 'e', 'f', 'g', 'h'].map(mutant(csrc, 'a', it, 'to ' + it)).join(',\n  ')
	r = t.spec('mutate', m + '/cases.json', '{"test": "sh ${m}/cases.sh", "build": "sh ${m}/bfail.sh", "mutants": [${cm}]}')
	t.expect_exit('verdicts', 1, r)
	t.has('verdicts', r.out, r'to b\) \| INVALID: does not build \(line one\) \|$')
	t.has('verdicts', r.out, r'to c\) \| INVALID: does not compile \(x.v:1:1: error: bad\) \|$')
	t.has('verdicts', r.out, r'to d\) \| KILLED by test_named \|$')
	t.has('verdicts', r.out, r'to e\) \| \*\*SURVIVED\*\* \|$')
	t.has('verdicts', r.out, r'to f\) \| KILLED \(exit 3, no test named: one\) \|$')
	t.has('verdicts', r.out, r'to g\) \| KILLED by test_hung \|$')
	t.has('verdicts', r.out, r'to h\) \| KILLED \(exit 3, no test named: second\) \|$')
	cruns := text_of(m + '/caseruns').split_into_lines()
	t.cases++
	if cruns.filter(it == 'b').len != 0 || cruns.filter(it == 'g').len != 1 {
		t.fail('verdicts', 'the tests ran ${cruns.filter(it == 'b').len} times for the build that fails, wanted 0, and ${cruns.filter(it == 'g').len} times for the timeout, wanted 1')
	}
	t.cases++
	if text_of(m + '/bruns').split_into_lines()#[-1..] != ['a'] {
		t.fail('verdicts', 'the last build was not of the restored source: ${text_of(m + '/bruns').split_into_lines()}')
	}

	// The unmutated tests run again after every fourth mutant applied, while mutants are left:
	// not after one that could not be applied, not after the last.
	mc := m + '/mc'
	t.put(mc + '/src.txt', 'a\n')
	four := '{"file": "${mc}/src.txt", "line": 9, "find": "a", "replace": "b"},\n  ' + [
		'aa',
		'ab',
		'ac',
		'ad',
	].map(mutant(mc + '/src.txt', 'a', it, it)).join(',\n  ')
	r = t.spec('mutate', m + '/four.json', '{"tree": "${mc}", "jobs": 1, "test": "${plain}", "mutants": [${four}]}')
	t.has('every fourth', r.out, r'the unmutated tests ran 2 times')
	six := ['aa', 'ab', 'ac', 'ad', 'ae', 'af'].map(mutant(mc + '/src.txt', 'a', it, it)).join(',\n  ')
	r = t.spec('mutate', m + '/six.json', '{"tree": "${mc}", "jobs": 1, "test": "${plain}", "mutants": [${six}]}')
	t.expect_exit('every fourth, six', 1, r)
	t.has('every fourth, six', r.out, r'the unmutated tests ran 3 times')
	t.lacks('every fourth, six', r.out, 'a control after every')
	t.lacks('every fourth, six', r.out, 'no control between')
	// control_every sets that cadence: 2 runs a control after the second and the fourth of six
	// mutants (the last has none after it), 1 after each but the last, -1 none, and -2 is refused
	// before any test runs. Only a value other than 4 is named in the summary.
	// trace: six mutants, one job, two runs before the mutants: control_every 2 gives 2 + 2 = 4
	// controls: the unchanged six above ran 3 times, no note; -2 must exit 2 and run nothing
	for ce, want in {
		'2':  'ran 4 times.*; a control after every 2 mutants'
		'1':  'ran 7 times.*; a control after every 1 mutants'
		'-1': 'ran 2 times.*; no control between mutants'
	} {
		r = t.spec('mutate', '${m}/six_ce${ce}.json',
			'{"tree": "${mc}", "jobs": 1, "control_every": ${ce}, "test": "${plain}", "mutants": [${six}]}')
		t.expect_exit('control_every ${ce}', 1, r)
		t.has('control_every ${ce}', r.out, want)
	}
	r = t.spec('mutate', '${m}/six_ce-2.json',
		'{"tree": "${mc}", "jobs": 1, "control_every": -2, "test": "${plain}", "mutants": [${six}]}')
	t.expect_exit('control_every -2', 2, r)
	t.has('control_every -2', r.out, '"control_every" is -2')
	t.lacks('control_every -2', r.out, 'the unmutated tests ran')
	// With no test unstable under a mutant, neither line about unstable tests is printed.
	t.lacks('quietline', r.out, '^Failed in one')
	t.lacks('quietline', r.out, 'UNSTABLE')

	// A resume gives the report of the run it resumes: every field of the journal's rows counts.
	// The progress line says what each mutant gave and how long it took.
	jr := m + '/jr'
	t.put(jr + '/src.txt', 'a\n')
	t.plant('jr.sh', m + '/jr.sh', vars)
	jm := [mutant(jr + '/src.txt', 'a', 'b', 'jb'), mutant(jr + '/src.txt', 'a', 'aa', 'jaa'),
		'{"file": "${jr}/src.txt", "line": 9, "find": "a", "replace": "b", "note": "j9"}',
		mutant(jr + '/src.txt', 'a', 'c', 'jc'), mutant(jr + '/src.txt', 'a', 'd', 'jd'),
		mutant(jr + '/src.txt', 'a', 'e', 'je'), mutant(jr + '/src.txt', 'a', 'f', 'jf')].join(',\n  ')
	jspec := '{"tree": "${jr}", "jobs": 1, "test": "sh ${m}/jr.sh", "control_may_fail": true, "mutants": [${jm}]}'
	first := t.spec('mutate', m + '/jr.json', jspec)
	t.expect_exit('journal', 1, first)
	t.has('journal', first.out, r'the unmutated tests ran 3 times, exits \[1, 0, 0\]')
	t.has('journal', first.out, r'jc\) \| KILLED \(exit 1, no test named: V panic: once\) \|$')
	t.has('journal', first.out, r'jf\) \| KILLED \(the tests crashed: V panic: other\) \|$')
	t.has('journal', first.out, r'jd\) \| KILLED \(exit 3, no test named: first d\) \|$')
	t.has('journal', first.out, '^FLAKY.*test_first_only')
	t.lacks('journal', first.out, '^FLAKY.*test_wobble')
	t.has('journal', first.out, r'je\) \| UNSTABLE: test_wobble failed in one of two runs \|$')
	t.has('journal', first.out, '^Failing whenever the file is edited.*test_hashes')
	t.has('progress', first.out, r'^\[[1-7]/7\] k[0-9a-f]{8} src.txt:9 INVALID: no such line \([0-9]+ s, folder 1\)$')
	t.has('progress', first.out, r'^\[[1-7]/7\] k[0-9a-f]{8} src.txt:1 failing: test_real \(')
	t.has('progress', first.out, r'^\[[1-7]/7\] k[0-9a-f]{8} src.txt:1 passing \(')
	t.has('progress', first.out, r'^\[[1-7]/7\] k[0-9a-f]{8} src.txt:1 exit 3 \([1-9][0-9]* s, folder 1\)$')
	again := t.spec('mutate', m + '/jr.json', jspec)
	t.expect_exit('journal resumed', 1, again)
	t.has('journal resumed', again.out, '^Resumed 7 of 7 mutants')
	t.has('journal resumed', again.out, r'the unmutated tests ran 5 times, exits \[1, 0, 0, 0, 0\]')
	report := fn (out string) []string {
		return out.split_into_lines().filter(it.starts_with('| ') || it.starts_with('FLAKY')
			|| it.starts_with('Failing') || it.contains(' survived.')
			|| it.contains(' could not be tested'))
	}
	t.cases++
	if report(first.out) != report(again.out) {
		t.fail('journal resumed', 'the resumed report differs from the first:')
		show(report(first.out).filter(it !in report(again.out)), 6)
		show(report(again.out).filter(it !in report(first.out)), 6)
	}

	// A test that fails in only one of a mutant's two runs is set aside for that mutant only: the
	// mutant reads UNSTABLE when one run passed (but for ignored tests), neither killed nor
	// survived, and another mutant that the test fails every time is killed by it. Two runs that
	// both fail, under different names, are a kill. FLAKY names only tests that change between
	// unmutated runs. A resume gives the same report.
	un := m + '/un'
	t.put(un + '/src.txt', 'a\n')
	t.plant('unstable.sh', m + '/unstable.sh', vars)
	um := ['u', 'k', 'w', 'x', 'v', 'i'].map(mutant(un + '/src.txt', 'a', it, 'u' + it)).join(',\n  ')
	uspec := '{"tree": "${un}", "jobs": 1, "test": "sh ${m}/unstable.sh", "ignore_tests": ["test_ignored"], "mutants": [${um}]}'
	r = t.spec('mutate', m + '/un.json', uspec)
	t.expect_exit('unstable', 1, r)
	t.has('unstable', r.out, r'uu\) \| UNSTABLE: test_shared failed in one of two runs \|$')
	t.has('unstable', r.out, r'uk\) \| KILLED by test_shared \|$')
	t.has('unstable', r.out, r'uw\) \| KILLED \(exit 1, no test named: x_test.v:5: fn test_two\) \|$')
	t.has('unstable', r.out, r'ux\) \| KILLED by test_real \|$')
	t.has('unstable', r.out, r'uv\) \| UNSTABLE: test_once failed in one of two runs \|$')
	// An ignored test that fails in one run only is no reason for UNSTABLE, and is not listed.
	t.has('unstable', r.out, r'ui\) \| \*\*SURVIVED\*\* \|$')
	t.lacks('unstable', r.out, '^FLAKY')
	t.lacks('unstable', r.out, '^Failing without a mutant.*test_(shared|one|two|extra|once)')
	t.has('unstable', r.out, r'^Failed in one of the two runs with a mutant.*: #1 test_shared; #3 test_one, test_two; #4 test_extra; #5 test_once$')
	t.has('unstable', r.out, r'^2 are UNSTABLE')
	t.has('unstable', r.out, r'^1 survived')
	uagain := t.spec('mutate', m + '/un.json', uspec)
	t.has('unstable resumed', uagain.out, '^Resumed 6 of 6 mutants')
	t.cases++
	ureport := fn (out string) []string {
		return out.split_into_lines().filter(it.starts_with('| ') || it.starts_with('FLAKY')
			|| it.starts_with('Failed in one') || it.contains(' UNSTABLE'))
	}
	if ureport(r.out) != ureport(uagain.out) {
		t.fail('unstable resumed', 'the resumed report differs from the first:')
		show(ureport(r.out).filter(it !in ureport(uagain.out)), 6)
		show(ureport(uagain.out).filter(it !in ureport(r.out)), 6)
	}

	// A journal row is of one file: the same mutant in a file of the same name in another folder is
	// run, not resumed.
	rk := m + '/rk'
	t.put(rk + '/a/s.txt', 'a\n')
	t.put(rk + '/b/s.txt', 'a\n')
	t.put(m + '/rk.json', '{"tree": "${rk}", "jobs": 1, "test": "grep -q a a/s.txt", "mutants": [${mutant(rk +
		'/a/s.txt', 'a', 'b', 'same')}]}\n')
	r = t.probe(['mutate', m + '/rk.json'])
	t.has('row of one file', r.out, r'same\) \| KILLED \(exit 1, no test named')
	t.put(m + '/rk.json', '{"tree": "${rk}", "jobs": 1, "test": "grep -q a a/s.txt", "mutants": [${mutant(rk +
		'/b/s.txt', 'a', 'b', 'same')}]}\n')
	r = t.probe(['mutate', m + '/rk.json'])
	t.lacks('row of one file', r.out, '^Resumed')
	t.has('row of one file', r.out, r'same\) \| \*\*SURVIVED\*\*')

	// The default work folder is a new one in the temp folder, removed at the end; a work folder
	// with a space in its name works, and holds no copy after the run; a build runs in the tree
	// and in the copies, never where vprobe was started.
	dw := m + '/dw'
	t.put(dw + '/src.txt', 'a\n')
	d := m + '/tmpd'
	os.mkdir_all(d) or { t.stop('cannot make ${d}') }
	os.rm(m + '/pwds') or {}
	t.put(m + '/dw.json', '{"tree": "${dw}", "jobs": 1, "test": "${plain}", "build": "pwd >> ${m}/dwbuilds", "mutants": [${mutant(dw +
		'/src.txt', 'a', 'b', 'dw')}]}\n')
	r = run(t.tmp, [t.probe, 'mutate', m + '/dw.json'], env_with({
		'TMPDIR': d
	}), probe_limit)
	t.expect_exit('default work', 0, r)
	t.has('default work', text_of(m + '/pwds'), '^' + os.real_path(d) +
		r'/vprobe_mutate_[0-9]+_[0-9a-f]{16}/copy_1$')
	t.lacks('default work removed', listing(d), '.')
	t.lacks('build where started', text_of(m + '/dwbuilds'), '^' + os.real_path(t.tmp) + r'$')
	r = t.spec('mutate', m + '/space.json', '{"tree": "${dw}", "jobs": 2, "work": "${m}/w s", "test": "${plain}", "mutants": [${mutant(dw +
		'/src.txt', 'a', 'b', 'space')}]}')
	t.expect_exit('work with a space', 0, r)
	t.has('work with a space', r.out, r'space\) \| KILLED by test_real')
	t.lacks('work with a space', listing(m + '/w s'), 'copy_')
}

// verdict_cases runs the cases written for the planted bugs of `cmd_mutate` that the cases above
// let through: the lists of changed functions and constants, the checks that stop a run, the order
// of the null mutants, the journal rows a resume takes, and the lines and exit code of the report.
fn (mut t T) verdict_cases() {
	m := t.tmp + '/vm'

	// Two functions and two constants changed: each is listed once, in the order of the file.
	code := 'module main\n\nconst ka = @A@\nconst kb = @B@\n\nfn fa(x int) int {\n\tif x > @A@ {\n\t\treturn 0\n\t}\n\treturn x\n}\n\nfn fb(x int) int {\n\tif x > @B@ {\n\t\treturn 0\n\t}\n\treturn x\n}\n'
	t.put(m + '/ch.v', code.replace('@A@', '12').replace('@B@', '22'))
	t.put(m + '/ch_base.v', code.replace('@A@', '10').replace('@B@', '20'))
	chspec := '{"test": "true", "source": "${m}/ch.v", "changed_from": "${m}/ch_base.v"'
	t.put(m + '/ch.json', chspec + '}\n')
	mut r := t.probe(['mutate', m + '/ch.json', '--list'])
	t.expect_exit('changed lists', 0, r)
	t.has('changed lists', r.out, r'added to `functions`: fa, fb$')
	t.has('changed lists', r.out, r'each halved and doubled: ka, kb$')
	// The constants' mutants come first in the list.
	t.has('changed lists', r.out, r'^\| 1 \| .*const ka: the value halved')
	t.put(m + '/named.json', chspec + ', "functions": ["fa", "fb"]}\n')
	r = t.probe(['mutate', m + '/named.json', '--list'])
	t.has('named already', r.out, r'added to `functions`: none$')

	// A run needs both a test and a mutant.
	src := m + '/src.txt'
	t.put(src, 'a\n')
	r = t.spec('mutate', m + '/nomutants.json', '{"test": "true"}')
	t.expect_exit('no mutants', 2, r)
	t.has('no mutants', r.out, 'mutate needs test and mutants')
	r = t.spec('mutate', m + '/notest.json', '{"mutants": [${mutant(src, 'a', 'b', 'x')}]}')
	t.expect_exit('no test', 2, r)
	t.has('no test', r.out, 'mutate needs test and mutants')

	// The message names the first file that is not in the tree, and the first command that names it.
	tr := m + '/tree'
	t.put(tr + '/f1.txt', 'a\n')
	t.put(tr + '/f2.txt', 'x\n')
	t.put(m + '/out1.txt', 'a\n')
	t.put(m + '/out2.txt', 'a\n')
	outs := [mutant(m + '/out1.txt', 'a', 'b', 'o1'), mutant(m + '/out2.txt', 'a', 'b', 'o2')].join(', ')
	r = t.spec('mutate', m + '/outs.json', '{"tree": "${tr}", "test": "true", "mutants": [${outs}]}')
	t.expect_exit('first outside file', 2, r)
	t.has('first outside file', r.out, r'the mutant file .*/out1\.txt is not a file in the tree')
	r = t.spec('mutate', m + '/cmds.json', '{"tree": "${tr}", "test": "ls ${tr}", "build": "cat ${tr}/f1.txt", "mutants": [${mutant(tr +
		'/f1.txt', 'a', 'b', 'x')}]}')
	t.expect_exit('first command', 2, r)
	t.has('first command', r.out, r'the command `ls .* names the tree')

	// In place, the message names the first file that has a backup.
	for f in ['b1', 'b2'] {
		t.put('${m}/${f}.txt', 'a\n')
		t.put('${m}/${f}.txt.vprobe-orig', 'a\n')
	}
	backs := ['b1', 'b2'].map(mutant('${m}/${it}.txt', 'a', 'b', it)).join(', ')
	r = t.spec('mutate', m + '/backs.json', '{"test": "true", "mutants": [${backs}]}')
	t.expect_exit('first backup', 2, r)
	t.has('first backup', r.out, r'/b1\.txt\.vprobe-orig exists')

	// A clean run, `jobs` 1 without a tree included, prints none of the lines listed here.
	r = t.spec('mutate', m + '/clean.json', '{"jobs": 1, "test": "grep -q a ${src}", "mutants": [${mutant(src, 'a', 'b', 'killed')}]}')
	t.expect_exit('clean report', 0, r)
	for line in ['^FLAKY', '^TIME LIMIT', '^Failing without a mutant', '^Failed in one', 'do not apply',
		'could not be tested', 'are UNSTABLE', 'among the killers', 'disposition problems'] {
		t.lacks('clean report', r.out, line)
	}

	// A hand-written mutant that builds is judged, also when its note ends like a generated one's.
	r = t.spec('mutate', m + '/noted.json', '{"test": "true", "mutants": [${mutant(src, 'a', 'aa', 'x: the loop sees the first item only')}]}')
	t.expect_exit('note alone', 1, r)
	t.has('note alone', r.out, r'first item only\) \| \*\*SURVIVED\*\*')

	// Each name that killed three mutants is named, in the order of its first kill; two are not
	// enough.
	t.put(m + '/killers.sh', r'case "$(head -n1 "$1")" in
b|c) echo "x_test.v:1: fn test_a"; echo "x_test.v:2: fn test_b"; echo "x_test.v:3: fn test_two"; exit 1;;
d) echo "x_test.v:1: fn test_a"; echo "x_test.v:2: fn test_b"; exit 1;;
esac
exit 0
')
	bcd := ['b', 'c', 'd'].map(mutant(src, 'a', it, 'to ' + it)).join(', ')
	r = t.spec('mutate', m + '/killers.json', '{"test": "sh ${m}/killers.sh ${src}", "mutants": [${bcd}]}')
	t.expect_exit('killers', 0, r)
	t.has('killers', r.out, r'^`test_a` is among the killers of 3 mutants')
	t.has('killers', r.out, r'^`test_b` is among the killers of 3 mutants')
	t.lacks('killers', r.out, r'^`test_two` is among')
	t.before('killers', r.out, r'^`test_a` is among', r'^`test_b` is among')

	// A name that fails in every unmutated run is not FLAKY, and is listed once beside the names of
	// `ignore_tests`. Without "control_may_fail" the same red tests stop the run.
	t.put(m + '/red.sh', r'echo "x_test.v:1: fn test_red"
grep -q a "$1" || echo "x_test.v:2: fn test_real"
exit 1
')
	kill := mutant(src, 'a', 'b', 'killed')
	r = t.spec('mutate', m + '/redlist.json', '{"test": "sh ${m}/red.sh ${src}", "control_may_fail": true, "ignore_tests": ["test_other", "test_red"], "mutants": [${kill}]}')
	t.expect_exit('red listed', 0, r)
	t.has('red listed', r.out, r'show no kill: test_other, test_red$')
	t.lacks('red listed', r.out, '^FLAKY')
	r = t.spec('mutate', m + '/redstop.json', '{"test": "sh ${m}/red.sh ${src}", "mutants": [${kill}]}')
	t.expect_exit('red stops', 2, r)
	t.has('red stops', r.out, r'fails before any mutant \(exits')

	// A crash line of the second unmutated run counts as one of the unmutated crashes too.
	t.put(m + '/crash.sh', r'if [ "$(head -n1 "$1")" = a ]; then
	echo "x_test.v:1: fn test_red"
	if [ -e "$1.ran" ]; then echo "V panic: two"; else echo "V panic: one"; fi
	touch "$1.ran"
else
	echo "V panic: two"
fi
exit 1
')
	r = t.spec('mutate', m + '/crash.json', '{"test": "sh ${m}/crash.sh ${src}", "control_may_fail": true, "mutants": [${kill}]}')
	t.has('second crash', r.out, r'killed\) \| KILLED \(exit 1, no test named: V panic: two\)')

	// When the unmutated tests reach the time limit, a mutant that fails fast is still killed, and
	// one that does not compile stays invalid.
	t.put(m + '/limit.sh', r'case "$(head -n1 "$1")" in
b) echo "x_test.v:2: fn test_real"; exit 1;;
c) echo "x.v:1:1: error: bad"; exit 124;;
esac
echo "x_test.v:1: fn test_red"
exit 124
')
	bc := ['b', 'c'].map(mutant(src, 'a', it, 'to ' + it)).join(', ')
	r = t.spec('mutate', m + '/limit.json', '{"test": "sh ${m}/limit.sh ${src}", "control_may_fail": true, "mutants": [${bc}]}')
	t.has('after a limit', r.out, r'to b\) \| KILLED by test_real')
	t.has('after a limit', r.out, r'to c\) \| INVALID: does not compile')

	// An UNSTABLE mutant alone makes the run incomplete.
	t.put(m + '/wobble.sh', r'[ "$(head -n1 "$1")" = a ] && exit 0
[ -e "$1.once" ] && exit 0
touch "$1.once"
echo "x_test.v:3: fn test_shared"
exit 1
')
	r = t.spec('mutate', m + '/wobble.json', '{"test": "sh ${m}/wobble.sh ${src}", "mutants": [${mutant(src, 'a', 'u', 'once')}]}')
	t.expect_exit('unstable alone', 1, r)
	t.has('unstable alone', r.out, '^0 survived')
	t.has('unstable alone', r.out, '^1 are UNSTABLE')

	// A survivor with its own row in `dispositions` gets no request for one and no complaint.
	dspec := '{"test": "true", "mutants": [${mutant(src, 'a', 'aa', 'kept')}]'
	t.put(m + '/disp.json', dspec + '}\n')
	r = t.probe(['mutate', m + '/disp.json', '--list'])
	key := r.out.all_after('| 1 | ').all_before(' |')
	t.put(m + '/disp.tsv', '1\t${key}\tlimit\tnothing reads it\n')
	t.put(m + '/disp2.json', dspec + ', "dispositions": "${m}/disp.tsv"}\n')
	r = t.probe(['mutate', m + '/disp2.json'])
	t.has('disposed', r.out, r'kept\) \| \*\*SURVIVED\*\*')
	t.lacks('disposed', r.out, 'Every survivor needs')
	t.lacks('disposed', r.out, 'disposition problems')

	// A command that cannot be started gives the exit code -1, which is not 0: an unmutated run
	// that does so stops the run, and a mutant's run that does so did not pass. Here the only
	// `timeout` vprobe finds is a shim, which the tests remove.
	shims := m + '/shims'
	timeout := os.find_abs_path_of_executable('timeout') or {
		t.fail('negative exit', 'no timeout on PATH')
		return
	}
	shim := 'PATH=/usr/bin:/bin exec ${timeout} "$@"\n'
	gone := fn [mut t, m, shims, shim] (name string, script string, extra string) Ran {
		t.put(shims + '/timeout', '#!/bin/sh\n' + shim)
		os.chmod(shims + '/timeout', 0o755) or { t.stop('cannot chmod the shim') }
		t.put(m + '/' + name + '.sh', script)
		t.put(m + '/' + name + '.json', '{"test": "sh ${m}/${name}.sh ${m}/src.txt", ${extra}"mutants": [${mutant(m +
			'/src.txt', 'a', 'b', name)}]}\n')
		return run(t.tmp, [t.probe, 'mutate', m + '/' + name + '.json'], env_with({
			'PATH': shims
		}), probe_limit)
	}
	drop := '/bin/rm ${shims}/timeout'
	r = gone('nostart', 'grep -q "null mutant" "\$1" && ${drop}\nexit 0\n', '')
	t.has('mutant not started', r.out, r'nostart\) \| KILLED \(exit -1, no test named')
	r = gone('norerun', 'if [ "$(head -n1 "$1")" = b ]; then\n\t${drop}\n\techo "x_test.v:2: fn test_real"\n\texit 1\nfi\nexit 0\n',
		'')
	t.has('rerun not started', r.out, r'norerun\) \| KILLED \(exit -1, no test named')
	r = gone('nocontrol', '${drop}\nexit 0\n', '"fail_regex": "failed", ')
	t.expect_exit('control not started', 2, r)
	t.has('control not started', r.out, r'fails before any mutant \(exits \[0, -1\]')

	// One null mutant per file, in the order of the mutants, and none again on a resume. A resume
	// takes each mutant once, and only from a journal whose first row is its head.
	nulled := m + '/nulled'
	t.put(m + '/order.sh', 'grep -l "null mutant" *.txt >> ${nulled}\nexit 0\n')
	three := [mutant(tr + '/f1.txt', 'a', 'b', 'one'), mutant(tr + '/f2.txt', 'x', 'y', 'two'),
		mutant(tr + '/f2.txt', 'x', 'z', 'three')].join(', ')
	ospec := '{"tree": "${tr}", "jobs": 1, "test": "sh ${m}/order.sh", "mutants": [${three}]}'
	r = t.spec('mutate', m + '/order.json', ospec)
	t.expect_exit('nulls', 1, r)
	t.same_file('nulls', nulled, 'f1.txt\nf2.txt')
	journal := m + '/order.json.journal'
	r = t.spec('mutate', m + '/order.json', ospec)
	t.has('nulls resumed', r.out, '^Resumed 3 of 3 mutants')
	t.same_file('nulls resumed', nulled, 'f1.txt\nf2.txt')
	// A resume that lacks one file's null mutant runs that file's, not another's.
	kept := text_of(journal).split_into_lines().filter(!(it.contains('"kind":"null"')
		&& it.contains('f2.txt')))
	t.put(journal, kept.join('\n') + '\n')
	r = t.spec('mutate', m + '/order.json', ospec)
	t.has('one null missing', r.out, '^Resumed 3 of 3 mutants')
	t.same_file('one null missing', nulled, 'f1.txt\nf2.txt\nf2.txt')
	rows := text_of(journal).split_into_lines().filter(it.contains('"kind":"mutant"'))
	if rows.len == 0 {
		t.fail('row twice', 'the journal holds no mutant row')
		return
	}
	t.put(journal, text_of(journal).trim_right('\n') + '\n' + rows[0] + '\n')
	r = t.spec('mutate', m + '/order.json', ospec)
	t.has('row twice', r.out, '^Resumed 3 of 3 mutants')
	t.put(journal, text_of(journal).replace_once('"kind":"head"', '"kind":"other"'))
	r = t.spec('mutate', m + '/order.json', ospec)
	t.has('no head row', r.out, '^The journal is for another tree or spec')
	t.lacks('no head row', r.out, '^Resumed')
}

// red_case: tests that are red without a mutant stop the run, unless the spec allows judging
// by names.
fn (mut t T) red_case() {
	m := t.tmp + '/m'
	src := m + '/dummy.txt'
	t.put(src, 'a\n')
	// The stop message ends with the first line the tests printed, and only that line.
	mut r := t.spec('mutate', m + '/red.json', '{"test": "echo red-first-line && echo red-second && exit 1", "mutants": [{"file": "${src}", "line": 1, "find": "a", "replace": "b"}]}')
	t.expect_exit('red', 2, r)
	t.has('red', r.out, r'fails before any mutant.*: red-first-line ?$')
	t.lacks('red', r.out, '^red-second')
	// A build that fails before any mutant stops the run with its first line.
	r = t.spec('mutate', m + '/redbuild.json', '{"test": "exit 0", "build": "echo nope && exit 1", "mutants": [{"file": "${src}", "line": 1, "find": "a", "replace": "b"}]}')
	t.expect_exit('build fails first', 2, r)
	t.has('build fails first', r.out, r'the build fails: nope ?, before any mutant')
	if is_windows {
		// On Windows a command that names the tree in other case names it too.
		tr := t.tmp + '/nc'
		t.put(tr + '/src.txt', 'a\n')
		upper := tr.to_upper().replace('/', '\\\\')
		r = t.spec('mutate', t.tmp + '/nc.json', '{"tree": "${tr}", "test": "findstr a ${upper}\\\\src.txt", "mutants": [${mutant(tr +
			'/src.txt', 'a', 'b', 'x')}]}')
		t.expect_exit('names the tree, case', 2, r)
		t.has('names the tree, case', r.out, 'names the tree')
	}
}

// place_case: a mutate run in place with no shell script, so that it runs on Windows too, where
// a run in place must not change folders.
fn (mut t T) place_case() {
	m := t.tmp + '/pl'
	src := m + '/src.txt'
	t.put(src, 'a\n')
	// findstr reads `/x` as an option: on Windows the path has backslashes, doubled in JSON.
	find := if is_windows { 'findstr a ${src.replace('/', '\\\\')}' } else { 'grep -q a ${src}' }
	r := t.spec('mutate', m + '/place.json', '{"test": "${find}", "mutants": [${mutant(src, 'a', 'b', 'in place')}]}')
	t.expect_exit('in place', 0, r)
	t.has('in place', r.out, r'in place\) \| KILLED \(exit 1, no test named')
	t.has('in place', r.out, r'^\[1/1\] k[0-9a-f]{8} src.txt:1 .*, folder 1\)$')
	t.same_file('in place', src, 'a')
}

// list_cases runs the mutants generated for named and for changed functions: listed in three cases,
// and run in one, which is left out on Windows.
fn (mut t T) list_cases() {
	m := t.tmp + '/m'
	// The mutants of a named function: one per clause, one per early-return guard.
	t.plant('pred.v', m + '/pred.v', {})
	t.plant('pred.v', m + '/pred_base.v', {})
	t.put(m + '/list.json', '{"test": "true", "source": "${m}/pred.v", "changed_from": "${m}/pred_base.v", "functions": ["is_lock_name", "pair"]}\n')
	mut r := t.probe(['mutate', m + '/list.json', '--list'])
	t.expect_exit('list', 0, r)
	t.has('list', r.out, r"pred.v:4 \| `!name.starts_with\('.'\) \|\| `")
	t.has('list', r.out, r"pred.v:4 \| ` \|\| !name.ends_with\('.lock'\)`")
	t.has('list', r.out, r'pred.v:7 .* -> `if false \{` \(is_lock_name: guard never fires\)')
	t.has('list', r.out, r'pred.v:10 \| `name.len > 6 && `')
	t.has('list', r.out, r'pred.v:10 \| ` && name\[1\] != `.``')
	// Several returned values are not one answer to replace.
	t.lacks('list', r.out, 'pair: the answer is always')

	// The functions come from what changed since an earlier revision of the file, and a lone
	// comparison, a call of a local string function and a guard with a comment under it get
	// mutants.
	t.plant('pred2.v', m + '/pred2.v', {})
	t.put(m + '/pred2_base.v', text_of(m + '/pred2.v').replace('found := spell(a) == b',
		'found := a == b'))
	t.put(m + '/list2.json', '{"test": "true", "source": "${m}/pred2.v", "changed_from": "${m}/pred2_base.v"}\n')
	r = t.probe(['mutate', m + '/list2.json', '--list'])
	t.expect_exit('list2', 0, r)
	t.has('list2', r.out, r'added to `functions`: same_place$')
	t.has('list2', r.out, r'pred2.v:9 \| `spell\(a\) == b` -> `true` \(same_place: the answer is always true\)')
	t.has('list2', r.out, r'pred2.v:9 \| `spell\(a\)` -> `a` \(same_place: spell\(\) dropped\)')
	t.has('list2', r.out, r'pred2.v:10 .* -> `if false \{` \(same_place: guard never fires\)')
	t.has('list2', r.out, r'pred2.v:14 \| `a == b` -> `false`')
	t.lacks('list2', r.out, 'pred2.v:18 ')

	// changed_lines_only keeps the generated mutants of the lines that differ from the base: the
	// changed comparison on line 9, and not the guard on line 10, which did not change.
	t.put(m + '/list3.json', '{"test": "true", "source": "${m}/pred2.v", "changed_from": "${m}/pred2_base.v", "changed_lines_only": true}\n')
	r = t.probe(['mutate', m + '/list3.json', '--list'])
	t.expect_exit('list3', 0, r)
	t.has('list3', r.out, r'pred2.v:9 \| `spell\(a\) == b` -> `true`')
	t.lacks('list3', r.out, 'pred2.v:10 ')
	t.has('list3', r.out, r'^changed_lines_only: [1-9][0-9]* generated mutants on unchanged lines left out')

	// The next run's spec holds the compiler's path as it is, which on Windows has backslashes
	// that JSON refuses, and it starts the built program by a path cmd was never tried with.
	if is_windows {
		return
	}
	// The two kinds of rev 205, run: an append that nothing reads survives, one that is read is
	// caught, and a look at the first entry of a map from another file does not apply.
	t.put(m + '/first/other.v', 'module main\n\nstruct Names {\n\tnames map[string]int\n}\n')
	t.put(m + '/first/first.v', "module main\n\nfn known(n Names, name string) int {\n\tmut unread := []int{}\n\tmut read := []int{}\n\tunread << 1\n\tread << 2\n\tshift := 2\n\tmut bits := 1 |\n\t\tshift << 8\n\tfound := [9, 2, bits]\n\tif 1 + 1 !in found {\n\t\treturn 0\n\t}\n\treturn if name in n.names { read.len } else { 0 }\n}\n\nfn main() {\n\tif known(Names{ names: { 'a': 1 } }, 'a') != 1 {\n\t\texit(1)\n\t}\n}\n")
	t.put(m + '/empty.v', '')
	t.put(m + '/first.json', '{"build": "${t.vexe} -w -o ${m}/first/prog ${m}/first", "test": "${m}/first/prog", "source": "${m}/first/first.v", "changed_from": "${m}/empty.v", "functions": ["known"]}\n')
	// Stderr is sent away: the report and its count of what does not apply are on stdout.
	r = run(t.tmp, ['/bin/sh', '-c', 'exec "$1" mutate "$2" 2>/dev/null', 'sh', t.probe,
		m + '/first.json'],
		env_with({}), probe_limit)
	t.expect_exit('first', 1, r)
	t.has('first', r.out, r'`unread << 1` -> `` \(known: the append is dropped\) \| \*\*SURVIVED\*\*')
	t.has('first', r.out, r'`read << 2` -> `` \(known: the append is dropped\) \| KILLED')
	t.has('first', r.out, r'`in n.names` .*the look is at the first entry only\) \| NOT APPLICABLE')
	// Dropping the second line of a shift leaves an expression that does not compile.
	t.has('first', r.out,
		r'`shift << 8` -> .*the append is dropped\) \| NOT APPLICABLE')
	t.has('first', r.out, r'`!in found` -> `!in found#\[\.\.1\]` .*\| KILLED')
	t.has('first', r.out, '^2 generated mutants do not apply')
}

// lines_of counts the lines of `file`, and 0 for a file that cannot be read.
fn lines_of(file string) int {
	return text_of(file).split_into_lines().len
}

// tree_cases runs the mutate cases with a `tree`: the copies, the journal and its resume, the
// check that the tests pass in a copy as in the tree, and the narrowed confirm run.
fn (mut t T) tree_cases() {
	m := t.tmp + '/tm'
	vars := {
		'@m@': m
	}
	src := m + '/tree/src.txt'
	t.put(src, 'a\n')
	t.put(m + '/tree/other.txt', 'one\n')
	t.plant('tree.sh', m + '/tree.sh', vars)
	three := '[' + [mutant(src, 'a', 'b', 'really fails'), mutant(src, 'a', 'aa', 'passes one'),
		mutant(src, 'a', 'ab', 'passes two')].join(',\n  ') + ']'
	spec := '{"tree": "${m}/tree", "jobs": 2, "test": "sh ${m}/tree.sh", "mutants": ${three}}'
	// Two copies: the run gives the verdicts of a serial run, leaves the tree as it was, and
	// writes a progress line and a journal row per mutant.
	mut r := t.spec('mutate', m + '/tree.json', spec)
	t.expect_exit('tree', 1, r)
	t.has('tree', r.out, r'really fails\) \| KILLED by test_real')
	t.has('tree', r.out, r'passes one\) \| \*\*SURVIVED\*\*')
	t.has('tree', r.out, r'passes two\) \| \*\*SURVIVED\*\*')
	t.has('tree', r.out, r'^\[3/3\] k[0-9a-f]{8} ')
	t.same_file('tree', src, 'a')
	t.cases++
	if os.exists(src + '.vprobe-orig') || os.exists(m + '/tree_mutated') {
		t.fail('tree', 'a mutant was applied to the tree, not to a copy: ${text_of(m + '/tree_mutated')}')
	}
	t.cases++
	rows := text_of(m + '/tree.json.journal').split_into_lines().filter(it.contains('"kind":"mutant"'))
	if rows.len != 3 {
		t.fail('tree', 'the journal holds ${rows.len} mutant rows, wanted 3')
	}
	// The same tree again: every mutant comes from the journal, only the unmutated runs are run
	// (one in the tree, one in each copy), and the verdicts are the same.
	before := lines_of(m + '/runs')
	r = t.spec('mutate', m + '/tree.json', spec)
	t.expect_exit('tree resumed', 1, r)
	t.has('tree resumed', r.out, '^Resumed 3 of 3 mutants from the journal')
	t.has('tree resumed', r.out, r'really fails\) \| KILLED by test_real')
	t.has('tree resumed', r.out, r'passes two\) \| \*\*SURVIVED\*\*')
	t.cases++
	if lines_of(m + '/runs') - before != 3 {
		t.fail('tree resumed', 'the tests ran ${lines_of(m + '/runs') - before} times, wanted 3')
	}
	// A file of the tree changed: the journal is set aside and every mutant runs again.
	t.put(m + '/tree/other.txt', 'two\n')
	before2 := lines_of(m + '/runs')
	r = t.spec('mutate', m + '/tree.json', spec)
	t.expect_exit('tree changed', 1, r)
	t.has('tree changed', r.out, '^The journal is for another tree or spec')
	t.lacks('tree changed', r.out, '^Resumed')
	t.cases++
	if lines_of(m + '/runs') - before2 < 7 {
		t.fail('tree changed', 'the tests ran ${lines_of(m + '/runs') - before2} times, wanted at least 7')
	}

	// A run killed during its third mutant keeps the two before it in the journal; the rerun
	// runs only the third.
	t.plant('killer.sh', m + '/killer.sh', vars)
	t.put(m + '/k/src.txt', 'a\n')
	ksrc := m + '/k/src.txt'
	ksurvive := '[' + [mutant(ksrc, 'a', 'aa', 'one'), mutant(ksrc, 'a', 'ab', 'two'),
		mutant(ksrc, 'a', 'ac', 'three')].join(',\n  ') + ']'
	kspec := '{"tree": "${m}/k", "jobs": 1, "work": "${m}/kwork", "test": "sh ${m}/killer.sh", "mutants": ${ksurvive}}'
	r = t.spec('mutate', m + '/kill.json', kspec)
	t.cases++
	if r.rc == 0 || r.rc == 1 {
		t.fail('killed', 'the run was not killed (exit ${r.rc})')
	}
	t.has('killed', r.out, r'^\[2/3\] ')
	krows := text_of(m + '/kill.json.journal').split_into_lines().filter(it.contains('"kind":"mutant"'))
	t.cases++
	if krows.len != 2 {
		t.fail('killed', 'the journal holds ${krows.len} mutant rows, wanted 2')
	}
	t.same_file('killed', ksrc, 'a')
	kbefore := lines_of(m + '/kruns')
	r = t.spec('mutate', m + '/kill.json', kspec)
	t.expect_exit('killed resumed', 1, r)
	t.has('killed resumed', r.out, '^Resumed 2 of 3 mutants from the journal')
	t.has('killed resumed', r.out, r'three\) \| \*\*SURVIVED\*\*')
	t.cases++
	// The tree's unmutated run, the copy's, and the third mutant.
	if lines_of(m + '/kruns') - kbefore != 3 {
		t.fail('killed resumed', 'the tests ran ${lines_of(m + '/kruns') - kbefore} times, wanted 3')
	}

	// A test that fails only when the copies run at once stops the run before any mutant.
	t.plant('shared.sh', m + '/shared.sh', vars)
	t.put(m + '/s/src.txt', 'a\n')
	r = t.spec('mutate', m + '/shared.json', '{"tree": "${m}/s", "jobs": 2, "test": "sh ${m}/shared.sh", "mutants": [${mutant(m +
		'/s/src.txt', 'a', 'b', 'x')}]}')
	t.expect_exit('shared', 2, r)
	t.has('shared', r.out, 'fail in a copy of the tree and not in the tree.*test_shared')

	// So does a test that needs what the copy leaves out (here a file named in tree_skip; in a
	// checkout, `.git`).
	t.plant('gitlike.sh', m + '/gitlike.sh', vars)
	t.put(m + '/g/src.txt', 'a\n')
	t.put(m + '/g/only_in_tree', '\n')
	// Two copies, each failing two names: every name is listed, once, in the order found.
	r = t.spec('mutate', m + '/gitlike.json', '{"tree": "${m}/g", "tree_skip": ["only_in_tree"], "jobs": 2, "test": "sh ${m}/gitlike.sh", "mutants": [${mutant(m +
		'/g/src.txt', 'a', 'b', 'x')}]}')
	t.expect_exit('gitlike', 2, r)
	t.has('gitlike', r.out, r'fail in a copy of the tree and not in the tree: test_needs_git, test_needs_git2\.')
	// The copies leave `.git` out with no tree_skip.
	t.plant('gitdir.sh', m + '/gitdir.sh', vars)
	t.put(m + '/gg/src.txt', 'a\n')
	t.put(m + '/gg/.git/HEAD', 'one\n')
	r = t.spec('mutate', m + '/gitdir.json', '{"tree": "${m}/gg", "jobs": 1, "test": "sh ${m}/gitdir.sh", "mutants": [${mutant(m +
		'/gg/src.txt', 'a', 'b', 'x')}]}')
	t.expect_exit('dotgit', 2, r)
	t.has('dotgit', r.out, r'fail in a copy of the tree and not in the tree: test_needs_dotgit\.')

	// A command that names the tree would run the tree's code from every copy: refused.
	r = t.spec('mutate', m + '/names.json', '{"tree": "${m}/tree", "test": "sh ${m}/tree.sh ${m}/tree/src.txt", "mutants": ${three}}')
	t.expect_exit('names the tree', 2, r)
	t.has('names the tree', r.out, 'names the tree')

	// The narrowed confirm run: a catch it repeats is confirmed by it alone; a catch it does
	// not repeat (a helper, which a name filter does not select) gets the full run again.
	t.plant('confirm.sh', m + '/confirm.sh', vars)
	csrc := m + '/c/src.txt'
	t.put(csrc, 'ab\n')
	two := '[' + [mutant(csrc, 'a', 'x', 'test fails'), mutant(csrc, 'b', 'c', 'helper fails')].join(',\n  ') + ']'
	r = t.spec('mutate', m + '/confirm.json', '{"tree": "${m}/c", "jobs": 1, "test": "sh ${m}/confirm.sh", "confirm": "sh ${m}/confirm.sh {tests}", "mutants": ${two}}')
	t.expect_exit('confirm', 0, r)
	t.has('confirm', r.out, r'test fails\) \| KILLED by test_real')
	t.has('confirm', r.out, r'helper fails\) \| KILLED by check_helper')
	calls := text_of(m + '/cfruns').split_into_lines()
	t.cases++
	if calls.filter(it == 'args:test_real').len != 1 || calls.filter(it == 'args:check_helper').len != 1
		|| calls.filter(it == 'args:').len != 6 {
		t.fail('confirm', 'the runs were ${calls}, wanted 6 full, one narrowed to test_real, one to check_helper')
	}

	// A journal row counts only for a mutant at the same place: the same mutant moved to another
	// line runs again.
	t.plant('lines.sh', m + '/lines.sh', vars)
	t.put(m + '/l/src.txt', 'a\na\n')
	lspec := '{"tree": "${m}/l", "jobs": 1, "test": "sh ${m}/lines.sh", "mutants": [{"file": "${m}/l/src.txt", "line": @L@, "find": "a", "replace": "aa", "note": "moved"}]}'
	r = t.spec('mutate', m + '/line.json', lspec.replace('@L@', '1'))
	t.expect_exit('moved', 0, r)
	r = t.spec('mutate', m + '/line.json', lspec.replace('@L@', '2'))
	t.expect_exit('moved', 0, r)
	t.lacks('moved', r.out, '^Resumed')
	t.has('moved', r.out, r'src.txt:2 \| `a` -> `aa` \(moved\) \| KILLED by test_real')

	// A work folder inside the tree would be copied into the copies: refused, unless tree_skip
	// leaves it out.
	r = t.spec('mutate', m + '/inside.json', '{"tree": "${m}/tree", "work": "${m}/tree/w", "test": "sh ${m}/tree.sh", "mutants": ${three}}')
	t.expect_exit('work inside', 2, r)
	t.has('work inside', r.out, 'hold one another')
	t.cases++
	if os.exists(m + '/tree/w') {
		t.fail('work inside', 'the refused work folder was left in the tree')
	}
	r = t.spec('mutate', m + '/inside2.json', '{"tree": "${m}/tree", "tree_skip": ["w"], "work": "${m}/tree/w", "test": "sh ${m}/tree.sh", "mutants": ${three}}')
	t.expect_exit('work inside, skipped', 1, r)
	t.has('work inside, skipped', r.out, r'really fails\) \| KILLED by test_real')
	os.rmdir_all(m + '/tree/w') or {}

	// The tree's path written with the other slash is still the tree's path.
	r = t.spec('mutate', m + '/names2.json', '{"tree": "${m}/tree", "test": "sh ${m}/tree.sh ${m}\\\\tree/src.txt", "mutants": ${three}}')
	t.expect_exit('names the tree, backslash', 2, r)
	t.has('names the tree, backslash', r.out, 'names the tree')

	// In place, a stop while handling an event (here a build that fails on the restored source,
	// the eighth build) leaves the file restored: the worker waits until the event is handled,
	// and starts no further mutant.
	t.plant('stopbuild.sh', m + '/stopbuild.sh', vars)
	ssrc := m + '/st/src.txt'
	t.put(ssrc, 'a\n')
	six := '[' + ['b', 'c', 'd', 'e', 'f', 'g'].map(mutant(ssrc, 'a', it, 'to ' + it)).join(',\n  ') + ']'
	r = t.spec('mutate', m + '/stop.json', '{"test": "true", "build": "sh ${m}/stopbuild.sh", "mutants": ${six}}')
	t.expect_exit('stop in place', 2, r)
	t.has('stop in place', r.out, 'the build fails: boom: the build broke, on the restored source')
	t.same_file('stop in place', ssrc, 'a')
	t.cases++
	if os.exists(ssrc + '.vprobe-orig') || lines_of(m + '/sbuilds') != 8 {
		t.fail('stop in place', 'a mutant was started after the stop: ${lines_of(m + '/sbuilds')} builds, backup ${os.exists(ssrc +
			'.vprobe-orig')}')
	}
}

// matrix_cases runs the matrix cases.
fn (mut t T) matrix_cases() {
	x := t.tmp + '/x'
	// base removes everything in cache; head keeps names ending in .keep and stops at a bare
	// ".keep".
	t.plant('base.sh', x + '/base.sh', {})
	t.plant('head.sh', x + '/head.sh', {})
	matrix := '{"base": "${x}/base.sh", "head": "${x}/head.sh", "cmd": "sh {bin} {root}",
  "setup": "mkdir -p {root}/cache && echo old > {root}/cache/old.txt", "work": "${x}/work",
  "places": ["private: cache"],
  "shapes": [{"at": "cache", "label": "private, name", "shape": "{name}.keep", "values": {"name": "x"}}]}'
	mut r := t.spec('matrix', x + '/matrix.json', matrix)
	t.expect_exit('matrix', 1, r)
	t.has('matrix', r.out, r'private, name \| own_file \| 0 removed \| 0 kept \| DIFF object: base removed, head kept \| cache/x.keep')
	t.has('matrix', r.out, r'DIFF exit: base 0, head 3.*cache/\.keep')
	t.lacks('matrix', r.out, r'\| private \| own_file \|')
	t.has('matrix', r.out, r'NOT RUN: the other-owner kinds \(.*other_link_to_dir')
	t.lacks('matrix', r.out, '^NOTE: the spec was last changed before')

	// A spec older than the head build says so: what the build gained since has no row yet.
	time.sleep(1100 * time.millisecond)
	t.plant('head.sh', x + '/head.sh', {})
	r = t.probe(['matrix', x + '/matrix.json'])
	t.has('stale', r.out, '^NOTE: the spec was last changed before the head build was made')
	// This second run uses the work folder the first one made: vprobe takes its own folder again.
	t.expect_exit('reuse-work', 1, r)
	t.lacks('reuse-work', r.out, 'was not made by vprobe')

	// A cell that did not run is not a clean cell.
	r = t.spec('matrix', x + '/skip.json', '{"base": "${x}/base.sh", "head": "${x}/head.sh", "cmd": "sh {bin} {root}", "setup": "exit 7",
  "work": "${x}/work_skip", "places": ["private: cache"]}')
	t.expect_exit('skipped', 1, r)
	t.has('skipped', r.out, 'NOT RUN: setup failed')

	// One cell that could not be placed is enough: the two builds agree everywhere else.
	r = t.spec('matrix', x + '/occupied.json', '{"base": "${x}/base.sh", "head": "${x}/base.sh", "cmd": "sh {bin} {root}",
  "setup": "mkdir -p {root}/cache && echo old > {root}/cache/old.txt", "work": "${x}/work_occupied",
  "kinds": ["own_file"], "named": ["private: cache/old.txt"]}')
	t.expect_exit('occupied', 1, r)
	t.has('occupied', r.out, r'cache/old.txt \| own_file: not placed: something is already at that path')
	t.has('occupied', r.out, r'\(0 flagged, 0 same\)')

	// A difference in the control run alone (nothing placed) is flagged too.
	r = t.spec('matrix', x + '/control.json', '{"base": "${x}/base.sh", "head": "${x}/head.sh", "cmd": "sh {bin} {root}",
  "setup": "mkdir -p {root}/cache && touch {root}/cache/.keep", "work": "${x}/work_control"}')
	t.expect_exit('control', 1, r)
	t.has('control', r.out, 'DIFF exit: base 0, head 3')

	// With `prepare` every cell starts from a copy of the tree it built, with that tree's
	// content at the root itself, not one folder down. The command fails where the marker is
	// missing.
	t.plant('marker.sh', x + '/marker.sh', {})
	r = t.spec('matrix', x + '/prepare.json', '{"base": "${x}/marker.sh", "head": "${x}/marker.sh", "cmd": "sh {bin} {root}",
  "prepare": "mkdir -p {root}/cache && echo m > {root}/tree_marker", "work": "${x}/work_prepare",
  "places": ["private: cache"]}')
	t.expect_exit('prepare', 0, r)
	t.has('prepare', r.out, 'user: base exit 0, removed [1-9][0-9]* paths; head exit 0')
	t.has('prepare', r.out, r'\(0 flagged, [1-9][0-9]* same\)')

	// The work folder must be the probe's own: an existing `root` in a foreign folder is not
	// deleted.
	t.put(x + '/foreign/root/data', 'precious\n')
	r = t.spec('matrix', x + '/foreign.json', '{"base": "${x}/base.sh", "head": "${x}/head.sh", "cmd": "sh {bin} {root}", "work": "${x}/foreign",
  "places": ["private: cache"]}')
	t.expect_exit('foreign', 2, r)
	t.has('foreign', r.out, 'was not made by vprobe')
	t.same_file('foreign', x + '/foreign/root/data', 'precious')

	// A relative `work` is the folder of that name where the probe was started. The probe works
	// inside it, so it must keep the full path: before, `root`, `template` and the run scripts
	// went one folder down, in relw/relw, and `{work}` read `relw`.
	os.mkdir_all(x + '/relrun2') or { t.stop('cannot make ${x}/relrun2') }
	t.put(x + '/relwork.json', '{"base": "${x}/base.sh", "head": "${x}/base.sh", "cmd": "echo {work} > ${x}/seen_rel; sh {bin} {root}",
  "setup": "mkdir -p {root}/cache", "work": "relw", "kinds": ["own_file"], "places": ["private: cache"]}\n')
	r = run(x + '/relrun2', [t.probe, 'matrix', x + '/relwork.json'], env_with({}), probe_limit)
	t.expect_exit('relative-work', 0, r)
	t.lacks('relative-work-nested', listing(x + '/relrun2/relw'), '^relw$')
	t.has('relative-work-marker', listing(x + '/relrun2/relw'), r'^\.vprobe-work$')
	t.has('relative-work-path', text_of(x + '/seen_rel'), '^' + os.real_path(x) + '/relrun2/relw$')
	// A relative `work` with `..` after a link is where the system reads it, in the parent of the
	// link's target, and `{work}` names it with no `..` left.
	os.mkdir_all(x + '/rl/real/inside') or { t.stop('cannot make ${x}/rl/real/inside') }
	os.symlink(x + '/rl/real/inside', x + '/relrun2/lnk') or {
		t.stop('cannot make the link ${x}/relrun2/lnk')
	}
	t.put(x + '/relwork_dd.json', text_of(x + '/relwork.json').replace('seen_rel', 'seen_rel_dd').replace('"relw"',
		'"lnk/../relw_dd"'))
	r = run(x + '/relrun2', [t.probe, 'matrix', x + '/relwork_dd.json'], env_with({}),
		probe_limit)
	t.expect_exit('relative-work-dotdot', 0, r)
	t.has('relative-work-dotdot-marker', listing(x + '/rl/real/relw_dd'), r'^\.vprobe-work$')
	t.has('relative-work-dotdot-path', text_of(x + '/seen_rel_dd'), '^' + os.real_path(x) +
		'/rl/real/relw_dd$')
	// An absolute `work` is used as given: `{work}` keeps the link and the `..`.
	t.put(x + '/abswork_dd.json', text_of(x + '/relwork.json').replace('seen_rel', 'seen_abs_dd').replace('"relw"',
		'"${x}/relrun2/lnk/../abs_dd"'))
	r = run(x + '/relrun2', [t.probe, 'matrix', x + '/abswork_dd.json'], env_with({}),
		probe_limit)
	t.expect_exit('absolute-work-dotdot', 0, r)
	t.has('absolute-work-dotdot-marker', listing(x + '/rl/real/abs_dd'), r'^\.vprobe-work$')
	t.has('absolute-work-dotdot-path', text_of(x + '/seen_abs_dd'), '^' + x +
		'/relrun2/lnk/\\.\\./abs_dd$')

	// Without `work` the probe makes a folder of its own in the temp folder: mode 700, a name
	// with a random part, so nothing planted at the old name `vprobe_<pid>` is used. It is
	// removed when the probe ends, a failed run included (rev 129). `cmd` records the folder it
	// runs in.
	d := x + '/tmpd'
	os.mkdir_all(d) or { t.stop('cannot make ${d}') }
	os.mkdir_all(x + '/elsewhere') or { t.stop('cannot make ${x}/elsewhere') }
	in_d := env_with({
		'TMPDIR': d
	})
	t.put(x + '/default.json', '{"base": "${x}/base.sh", "head": "${x}/base.sh", "cmd": "ls -ld {work} > ${x}/seen; sh {bin} {root}",
  "setup": "mkdir -p {root}/cache", "kinds": ["own_file"], "places": ["private: cache"]}\n')
	default_run := [t.probe, 'matrix', x + '/default.json']
	r = run(t.tmp, default_run, in_d, probe_limit)
	t.expect_exit('default-work', 0, r)
	t.has('default-work', text_of(x + '/seen'), '^drwx------.* .*' + work_name)
	t.put(x + '/default_fails.json', '{"base": "${x}/base.sh", "head": "${x}/base.sh", "cmd": "sh {bin} {root}", "prepare": "exit 5",
  "places": ["private: cache"]}\n')
	r = run(t.tmp, [t.probe, 'matrix', x + '/default_fails.json'], in_d, probe_limit)
	t.expect_exit('default-work-failed', 2, r)
	t.has('default-work-failed', r.out, 'prepare failed')
	t.lacks('default-work-removed', listing(d), '.')
	// A relative temp folder: the probe works inside its folder, so it must keep the full path.
	os.mkdir_all(x + '/relrun/reltmp') or { t.stop('cannot make ${x}/relrun/reltmp') }
	r = run(x + '/relrun', default_run, env_with({
		'TMPDIR': 'reltmp'
	}), probe_limit)
	t.expect_exit('default-work-relative', 0, r)
	t.lacks('default-work-relative-removed', listing(x + '/relrun/reltmp'), '.')
	// A temp folder spelled with `..` after a link is where the system reads it: in the parent
	// of the link's target, not where removing `..` by text leads. `{work}` names that folder
	// with no `..` left, so a plain `cd` (which removes `..` by text) reaches it too.
	os.mkdir_all(x + '/dd/real/inside') or { t.stop('cannot make ${x}/dd/real/inside') }
	os.mkdir_all(x + '/dd/top') or { t.stop('cannot make ${x}/dd/top') }
	os.symlink(x + '/dd/real/inside', x + '/dd/top/lnk') or { t.stop('cannot make the link ${x}/dd/top/lnk') }
	dotdot := '{"base": "${x}/base.sh", "head": "${x}/base.sh", "cmd": "cd {work} && pwd -P > ${x}/seen_dd; sh {bin} {root}",
  "setup": "mkdir -p {root}/cache", "kinds": ["own_file"], "places": ["private: cache"]}\n'
	t.put(x + '/dotdot.json', dotdot)
	r = run(t.tmp, [t.probe, 'matrix', x + '/dotdot.json'], env_with({
		'TMPDIR': x + '/dd/top/lnk/..'
	}), probe_limit)
	t.expect_exit('default-work-dotdot', 0, r)
	t.has('default-work-dotdot', text_of(x + '/seen_dd'), '^' + os.real_path(x) + '/dd/real' +
		work_name)
	// An empty TMPDIR is the system's temp folder, /tmp, as before: on macOS vprobe reads
	// TMPDIR itself, and an empty one must not become the folder vprobe starts in.
	os.mkdir_all(x + '/emptyrun') or { t.stop('cannot make ${x}/emptyrun') }
	t.put(x + '/empty.json', dotdot.replace('seen_dd', 'seen_empty'))
	r = run(x + '/emptyrun', [t.probe, 'matrix', x + '/empty.json'], env_with({
		'TMPDIR': ''
	}), probe_limit)
	t.expect_exit('default-work-empty', 0, r)
	t.has('default-work-empty', text_of(x + '/seen_empty'), '^' + os.real_path('/tmp') + work_name)
	// A folder open to everyone, and a link to another folder, both planted at the old name.
	r = run(t.tmp, ['sh', '-c', r'mkdir -m 777 "$TMPDIR/vprobe_$$" && exec "$0" matrix "$1"', t.probe,
		x + '/default.json'], in_d, probe_limit)
	t.expect_exit('planted-folder', 0, r)
	// Only the planted folder (one `_`): the probe's own folders have two.
	planted := (os.ls(d) or { []string{} }).filter(it.count('_') == 1)
	t.lacks('planted-folder', planted.map(listing('${d}/${it}')).join('\n'), 'vprobe-work|root|template')
	r = run(t.tmp, ['sh', '-c', r'ln -s "$2" "$TMPDIR/vprobe_$$" && exec "$0" matrix "$1"', t.probe,
		x + '/default.json', x + '/elsewhere'], in_d, probe_limit)
	t.expect_exit('planted-link', 0, r)
	t.lacks('planted-link', listing(x + '/elsewhere'), '.')
}

// race_cases runs the race cases.
fn (mut t T) race_cases() {
	r := t.tmp + '/r'
	// Two copies cannot both hold the folder: one of them fails in every round.
	t.plant('held.sh', r + '/head.sh', {})
	mut ran := t.spec('race', r + '/race.json', '{"head": "${r}/head.sh", "cmd": "sh {bin} {root}", "work": "${r}/work", "copies": 2, "rounds": 3,
  "actor": "false"}')
	t.expect_exit('race', 1, ran)
	t.has('race', ran.out, 'rounds with a failing copy: 3/3')
	t.has('race', ran.out, r'could not take \{root\}/held')
	t.has('race', ran.out, r'the other party \(actor, in_pause\): [0-9]+ runs, [1-9][0-9]* failed')

	// No copy fails and the tree ends as one copy alone leaves it, yet one copy says it kept
	// the file the other removed: the line is flagged.
	t.plant('says.sh', r + '/says.sh', {})
	ran = t.spec('race', r + '/says.json', '{"head": "${r}/says.sh", "cmd": "sh {bin} {root}", "setup": "echo x > {root}/data",
  "work": "${r}/work_says", "copies": 2, "rounds": 3}')
	t.expect_exit('says', 1, ran)
	t.has('says', ran.out, 'rounds with a failing copy: 0/3')
	t.has('says', ran.out, 'final tree differs from one copy alone: 0/3')
	t.has('says', ran.out, 'lines one copy alone never prints')
	t.has('says', ran.out, r'[0-9]+x `kept \{root\}/data: busy`')

	// Copies that print what one copy alone prints are not flagged.
	t.plant('quiet.sh', r + '/quiet.sh', {})
	ran = t.spec('race', r + '/quiet.json', '{"head": "${r}/quiet.sh", "cmd": "sh {bin} {root}", "setup": "echo x > {root}/data",
  "work": "${r}/work_quiet", "copies": 2, "rounds": 3}')
	t.expect_exit('quiet', 0, ran)
	t.lacks('quiet', ran.out, 'never prints')

	// A held-open window: the program stops at the pause, the other party acts, the program
	// sees it.
	h := t.tmp + '/h'
	t.plant('prog.v', h + '/src/prog.v', {})
	before := text_of(h + '/src/prog.v')
	ran = t.spec('race', h + '/pause.json', '{"head": "${h}/prog", "cmd": "{bin} {root}", "work": "${h}/work", "copies": 1, "rounds": 2,
  "edits": [{"file": "${h}/src/prog.v", "line": 7, "find": "seen := ", "replace": "{pause}seen := "}],
  "build": "${t.vexe} -w -o ${h}/prog ${h}/src/prog.v", "in_pause": "touch {root}/marker"}')
	t.expect_exit('pause', 1, ran)
	t.has('pause', ran.out, 'the pause was reached in 2/2 rounds')
	t.has('pause', ran.out, 'the marker was there')
	t.has('pause', ran.out, 'extra: marker')
	t.same_file('pause', h + '/src/prog.v', before.trim_right('\n'))

	// A pause that is never reached is not a measurement.
	ran = t.spec('race', h + '/never.json', '{"head": "${h}/prog", "cmd": "true", "work": "${h}/work_never", "copies": 1, "rounds": 2,
  "in_pause": "touch {root}/marker"}')
	t.expect_exit('never', 1, ran)
	t.has('never', ran.out, 'NOT MEASURED in 2 rounds')
}

// trace_case runs the trace case.
fn (mut t T) trace_case() {
	d := t.tmp + '/t'
	t.plant('lib.v', d + '/lib.v', {})
	t.plant('lib_test.v', d + '/lib_test.v', {})
	r := t.spec('trace', d + '/trace.json', '{"test": "cd ${d} && ${t.vexe} -w lib_test.v", "source": "${d}/lib.v", "test_file": "${d}/lib_test.v",
  "functions": ["is_lock_name"]}')
	t.expect_exit('trace', 1, r)
	t.has('trace', r.out, '2 tests ran')
	t.has('trace', r.out, r'accepts `\.a\.#\.lock` \(such as `\.name\.7\.lock`\); no test brings that input through: lookup:')
	t.has('trace', r.out, r'accepts `\.a\.lock` .* no test brings that input through: walk:')
	t.has('trace', r.out, r'`a\.a` \| `notes\.txt` \| false')
	t.same_file('trace', d + '/lib.v', text_of('${here}/data/lib.v.in').replace('\r\n',
		'\n').trim_right('\n'))
	t.same_file('trace', d + '/lib_test.v', text_of('${here}/data/lib_test.v.in').replace('\r\n',
		'\n').trim_right('\n'))
}

// sibling_cases runs the siblings cases on the files of sibling_files.
fn (mut t T) sibling_cases() {
	s := t.tmp + '/s'
	mut r := t.spec('siblings', s + '/marker.json', '{"source": "${s}/sib.v", "changed_from": "${s}/sib_base.v", "markers": ["== gone_code"]}')
	t.expect_exit('siblings-marker', 1, r)
	t.has('siblings-marker', r.out, 'sites of `== gone_code`: wipe_one:14; wipe_two:24')
	t.has('siblings-marker', r.out, r'`is_ours`: near it in wipe_one:15; NOT in wipe_two$')
	// Without markers the shared call that one of them gained marks the situation.
	r = t.spec('siblings', s + '/auto.json', '{"source": "${s}/sib.v", "changed_from": "${s}/sib_base.v"}')
	t.expect_exit('siblings-auto', 1, r)
	t.has('siblings-auto', r.out, 'sites of `open_or_gone`: wipe_one:14; wipe_two:24')
	t.has('siblings-auto', r.out, r'`is_ours`: near it in wipe_one:15; NOT in wipe_two$')
	// Once the sibling has the check too, nothing is left to answer.
	r = t.spec('siblings', s + '/fixed.json', '{"source": "${s}/sib_fixed.v", "changed_from": "${s}/sib_base.v", "markers": ["== gone_code"]}')
	t.expect_exit('siblings-fixed', 0, r)
	t.has('siblings-fixed', r.out, '^0 rows')
}

// asm_case: asm without `work` gets the same private folder, removed at the end (rev 129). The
// two "assemblers" only record the folder they run in (`r1` inside the work folder).
fn (mut t T) asm_case() {
	a := t.tmp + '/a'
	os.mkdir_all(a + '/tmpd') or { t.stop('cannot make ${a}/tmpd') }
	t.put(a + '/asm.json', '{"sequences": ["nop"], "wrap": "{template}", "check": "true",
  "assemblers": [{"name": "one", "cmd": "ls -ld \$(cd .. && pwd) > ${a}/seen"}, {"name": "two", "cmd": "true"}]}\n')
	run(t.tmp, [t.probe, 'asm', a + '/asm.json'], env_with({
		'TMPDIR': a + '/tmpd'
	}), probe_limit)
	t.has('asm-default-work', text_of(a + '/seen'), r'^drwx------.* .*/vprobe_asm_[0-9]+_[0-9a-f]{16}$')
	t.lacks('asm-default-work-removed', listing(a + '/tmpd'), '.')
}

// faults_cases runs the faults cases on Linux, with three builds of data/lock.c.in: base never
// locks, head keeps the entry on any lock failure, fixed keeps it only when the lock is held.
fn (mut t T) faults_cases() {
	f := t.tmp + '/f'
	t.plant('lock.c', f + '/lock.c', {})
	for mode, name in ['base', 'head', 'fixed'] {
		built := run(f, ['cc', '-O2', '-DMODE=${mode}', '-o', '${f}/${name}', '${f}/lock.c'],
			env_with({}), probe_limit)
		if built.rc != 0 {
			t.stop('cannot build the faults program with cc:\n${built.out}')
		}
	}
	setup := '"setup": "mkdir -p {root}/cache/entry && echo x > {root}/cache/entry/data && : > {root}/cache/.entry.lock && env | grep -c VPROBE_FAULT >> {work}/setup_env; true"'
	locking := '{"call": "fcntl", "object": "cache/.entry.lock", "codes": [11, 13, 5, 37], "meanings": {"held": [11, 13], "failure": [5, 37]}}'
	others := '{"call": "open", "object": "cache/.entry.lock", "codes": [13], "meanings": {"failure": [13]}},
  {"call": "fstat", "object": "cache/.entry.lock", "codes": [5], "meanings": {"failure": [5]}}'
	mut r := t.spec('faults', f + '/head.json', '{"base": "${f}/base", "head": "${f}/head", "cmd": "{bin} {root}", "work": "${f}/work",
  ${setup}, "faults": [${locking}, ${others}]}')
	t.expect_exit('faults', 1, r)
	// Base never locks: its rows are not hit and it removes the entry, as its control does.
	t.has('faults', r.out, r'^\| fcntl \| cache/\.entry\.lock \| 11 .*\| held \| not hit: base never makes this call on the object; exit 0, as its control \| 1 hits, exit 0, keeps cache/entry, cache/entry/data \| DIFF base and head \|$')
	t.has('faults', r.out, r'^- base: exit 0, removed 2 paths \(cache/entry, cache/entry/data\)')
	// The four lock codes, held and not, give one report on head.
	t.has('faults', r.out, r'^- FLAG head, fcntl cache/\.entry\.lock: codes 11 \(held\), 13 \(held\), 5 \(failure\), 37 \(failure\) give one report: exit 0, keeps cache/entry')
	t.has('faults', r.out, r'^    kept entry: in use \(\{err\}\)$')
	// The open and fstat faults are hit where the program makes those calls.
	t.has('faults', r.out, r'^\| open \| cache/\.entry\.lock \| 13 .*\| 1 hits, exit 3, keeps')
	t.has('faults', r.out, r'^\| fstat \| cache/\.entry\.lock \| 5 .*\| 1 hits, exit 3, keeps')
	t.has('faults', r.out, r'^    cannot stat the lock: \{err\}$')
	// setup runs without the shim.
	t.lacks('faults-setup-env', text_of(f + '/work/setup_env'), '[1-9]')
	t.has('faults-setup-env', text_of(f + '/work/setup_env'), '^0$')
	// Every fault's codes are counted, both controls are printed in build order, the rows in
	// the order of `codes`, and a report of several lines keeps them all, in order, with the
	// blank one left out.
	t.has('faults', r.out, r'^# faults: 6 rows,')
	t.has('faults', r.out, r'^- head: exit 0, removed 2 paths \(cache/entry, cache/entry/data\)')
	t.before('faults', r.out, r'^- base: ', r'^- head: ')
	t.before('faults', r.out, r'^\| fcntl \| cache/\.entry\.lock \| 11 ', r'^\| fcntl \| cache/\.entry\.lock \| 13 ')
	t.before('faults', r.out, r'^\| fcntl \| cache/\.entry\.lock \| 5 ', r'^\| fcntl \| cache/\.entry\.lock \| 37 ')
	t.before('faults', r.out, r'^    kept entry: in use \(\{err\}\)$', r'^    entry: cache/entry$')
	t.lacks('faults', r.out, r'^    $')
	t.lacks('faults', r.out, r'^    \.\.\. \(\+')
	t.lacks('faults', r.out, r'^\(none\)$')
	// One report is printed once, however many codes share it.
	t.once('faults', r.out, r'^### head, fcntl cache/\.entry\.lock: codes 11 \(held\), 13 \(held\), 5 \(failure\), 37 \(failure\)$')

	// The fixed build tells held from failed: no code of one label shares a report with another.
	r = t.spec('faults', f + '/fixed.json', '{"base": "${f}/base", "head": "${f}/fixed", "cmd": "{bin} {root}", "work": "${f}/work_fixed",
  ${setup}, "faults": [${locking}]}')
	t.expect_exit('faults-fixed', 1, r)
	t.lacks('faults-fixed', r.out, '^- FLAG')
	t.has('faults-fixed', r.out, r'^### head, fcntl cache/\.entry\.lock: codes 11 \(held\), 13 \(held\)$')
	t.has('faults-fixed', r.out, r'^    cannot lock: \{err\}$')

	// A fault whose object the program never opens is an error, not a clean row.
	r = t.spec('faults', f + '/miss.json', '{"base": "${f}/base", "head": "${f}/head", "cmd": "{bin} {root}", "work": "${f}/work_miss",
  ${setup}, "faults": [{"call": "fcntl", "object": "cache/.other.lock", "codes": [11], "meanings": {"held": [11]}}]}')
	t.expect_exit('faults-never-hit', 2, r)
	t.has('faults-never-hit', r.out, r'^ERROR: 1 head rows never hit their fault: fcntl cache/\.other\.lock 11')
	t.has('faults-never-hit', r.out, r'\| NOT HIT; exit 0 \| ERROR: the fault was never hit on head')

	// A code under no label is refused before anything runs.
	r = t.spec('faults', f + '/bad.json', '{"base": "${f}/base", "head": "${f}/head", "cmd": "{bin} {root}",
  "faults": [{"call": "fcntl", "object": "cache/.entry.lock", "codes": [11, 5], "meanings": {"held": [11]}}]}')
	t.expect_exit('faults-meanings', 2, r)
	t.has('faults-meanings', r.out, 'code 5 must be under exactly one label of `meanings`, it is under 0')

	// A relative work folder is the one of that name where the probe was started (here `f`): the
	// fault is hit, `{work}` names that folder, and nothing is made in rel_work/rel_work.
	t.put(f + '/rel.json', '{"base": "${f}/base", "head": "${f}/head", "cmd": "{bin} {root}", "work": "rel_work",
  ${setup}, "faults": [{"call": "fcntl", "object": "cache/.entry.lock", "codes": [11], "meanings": {"held": [11]}}]}\n')
	r = run(f, [t.probe, 'faults', f + '/rel.json'], env_with({}), probe_limit)
	t.expect_exit('faults-relative-work', 1, r)
	t.has('faults-relative-work', r.out, r'^\| fcntl \| cache/\.entry\.lock \| 11 .*\| 1 hits, exit 0, keeps cache/entry, cache/entry/data \| DIFF base and head \|$')
	t.has('faults-relative-work-setup', text_of(f + '/rel_work/setup_env'), '^0$')
	if os.exists(f + '/rel_work/rel_work') {
		t.fail('faults-relative-work-nested', 'made ${f}/rel_work/rel_work')
	}
	// A work folder whose path LD_PRELOAD would split is refused.
	r = t.spec('faults', f + '/space.json', '{"base": "${f}/base", "head": "${f}/head", "cmd": "{bin} {root}", "work": "${f}/sp ace",
  "faults": [{"call": "fcntl", "object": "cache/.entry.lock", "codes": [11], "meanings": {"held": [11]}}]}')
	t.expect_exit('faults-space-work', 2, r)
	t.has('faults-space-work', r.out, 'holds a space or a colon, which LD_PRELOAD cannot take')
	r = t.spec('faults', f + '/colon.json', '{"base": "${f}/base", "head": "${f}/head", "cmd": "{bin} {root}", "work": "${f}/co:lon",
  "faults": [{"call": "fcntl", "object": "cache/.entry.lock", "codes": [11], "meanings": {"held": [11]}}]}')
	t.expect_exit('faults-colon-work', 2, r)
	t.has('faults-colon-work', r.out, 'holds a space or a colon, which LD_PRELOAD cannot take')

	// Head (any failure keeps the entry) against fixed: code 11 differs only in the file fixed
	// leaves, code 5 only in the exit code. Head as base flags its shared report too.
	r = t.spec('faults', f + '/diff.json', '{"base": "${f}/head", "head": "${f}/fixed", "cmd": "{bin} {root}", "work": "${f}/work_diff",
  ${setup}, "faults": [${locking}]}')
	t.expect_exit('faults-diff', 1, r)
	t.has('faults-diff', r.out, r'^\| fcntl \| cache/\.entry\.lock \| 11 .*\| 1 hits, exit 0, keeps cache/entry, cache/entry/data; creates cache/busy \| DIFF base and head \|$')
	t.has('faults-diff', r.out, r'^\| fcntl \| cache/\.entry\.lock \| 5 .*\| 1 hits, exit 0, keeps cache/entry, cache/entry/data \| 1 hits, exit 1, keeps cache/entry, cache/entry/data \| DIFF base and head \|$')
	t.has('faults-diff', r.out, r'^- FLAG base, fcntl cache/\.entry\.lock: codes 11 \(held\), 13 \(held\), 5 \(failure\), 37 \(failure\) give one report')
	t.before('faults-diff', r.out, r'^### base, ', r'^### head, ')
	t.before('faults-diff', r.out, r'^### head, fcntl cache/\.entry\.lock: codes 11 \(held\), 13 \(held\)$', r'^### head, fcntl cache/\.entry\.lock: codes 5 \(failure\), 37 \(failure\)$')

	// A row whose setup failed on one build did not run: it is neither a result nor a miss.
	for build in ['base', 'head'] {
		r = t.spec('faults', f + '/skip_${build}.json', '{"base": "${f}/base", "head": "${f}/head", "cmd": "{bin} {root}", "work": "${f}/work_skip_${build}",
  "setup": "case {bin} in */${build}) exit 7;; esac; mkdir -p {root}/cache/entry && : > {root}/cache/.entry.lock",
  "faults": [{"call": "fcntl", "object": "cache/.entry.lock", "codes": [11], "meanings": {"held": [11]}}]}')
		t.expect_exit('faults-skip-${build}', 1, r)
		t.has('faults-skip-${build}', r.out, r'^- ' + build + r': NOT RUN: setup failed \(exit 7\)')
		t.has('faults-skip-${build}', r.out, r'NOT RUN: setup failed \(exit 7\).*\| NOT RUN \|$')
	}

	// The probe's own paths are quoted in the command it writes: a `$` in the work folder.
	r = t.spec('faults', f + '/dollar.json', '{"base": "${f}/base", "head": "${f}/head", "cmd": "\'{bin}\' \'{root}\'", "work": "${f}/w\$x",
  "setup": "cd \'{root}\' && mkdir -p cache/entry && echo x > cache/entry/data && : > cache/.entry.lock",
  "faults": [{"call": "fcntl", "object": "cache/.entry.lock", "codes": [11], "meanings": {"held": [11]}}]}')
	t.expect_exit('faults-dollar-work', 1, r)
	t.has('faults-dollar-work', r.out, r'^\| fcntl \| cache/\.entry\.lock \| 11 .*\| 1 hits, exit 0, keeps')

	// The tree's path is shown as {root}, as given and as the system resolves it: the work folder
	// is reached through a link.
	os.mkdir_all(f + '/work_real') or { t.stop('cannot make work_real: ${err}') }
	os.symlink(f + '/work_real', f + '/work_link') or { t.stop('cannot link work_link: ${err}') }
	r = t.spec('faults', f + '/link.json', '{"base": "${f}/head", "head": "${f}/head", "cmd": "{bin} {root}; echo at {root}; cd {root} && echo real \$(pwd -P)", "work": "${f}/work_link",
  ${setup}, "faults": [{"call": "fcntl", "object": "cache/.entry.lock", "codes": [11], "meanings": {"held": [11]}}]}')
	t.expect_exit('faults-root-path', 0, r)
	t.has('faults-root-path', r.out, r'^    at \{root\}$')
	t.has('faults-root-path', r.out, r'^    real \{root\}$')
	t.lacks('faults-root-path', r.out, 'work_real')

	// A row that removes what its control kept says so.
	r = t.spec('faults', f + '/removes.json', '{"base": "${f}/fixed", "head": "${f}/fixed", "cmd": "{bin} {root} || rm -rf {root}/cache", "work": "${f}/work_removes",
  ${setup}, "faults": [{"call": "fcntl", "object": "cache/.entry.lock", "codes": [5], "meanings": {"failure": [5]}}]}')
	t.expect_exit('faults-removes', 0, r)
	t.has('faults-removes', r.out, r'^\| fcntl \| cache/\.entry\.lock \| 5 .*\| 1 hits, exit 0, removes cache, cache/\.entry\.lock \| same \|$')

	// A head row never hit is an error also when its base row did not run.
	r = t.spec('faults', f + '/miss_skip.json', '{"base": "${f}/base", "head": "${f}/head", "cmd": "{bin} {root}", "work": "${f}/work_miss_skip",
  "setup": "case {bin} in */base) exit 7;; esac; mkdir -p {root}/cache/entry && : > {root}/cache/.entry.lock",
  "faults": [{"call": "fcntl", "object": "cache/.other.lock", "codes": [11], "meanings": {"held": [11]}}]}')
	t.expect_exit('faults-never-hit-base-skipped', 2, r)
	t.has('faults-never-hit-base-skipped', r.out, r'^ERROR: 1 head rows never hit their fault: fcntl cache/\.other\.lock 11')
	t.has('faults-never-hit-base-skipped', r.out, r'\| NOT RUN: setup failed \(exit 7\): +\| NOT HIT; exit 0 \| ERROR: the fault was never hit on head')

	// One report for two meanings is enough for exit 1, with no row that differs; a run with
	// nothing flagged exits 0.
	r = t.spec('faults', f + '/flag_only.json', '{"base": "${f}/head", "head": "${f}/head", "cmd": "{bin} {root}", "work": "${f}/work_flag_only",
  ${setup}, "faults": [{"call": "fcntl", "object": "cache/.entry.lock", "codes": [11, 5], "meanings": {"held": [11], "failure": [5]}}]}')
	t.expect_exit('faults-flag-only', 1, r)
	t.lacks('faults-flag-only', r.out, 'DIFF')
	t.has('faults-flag-only', r.out, r'^- FLAG head, fcntl cache/\.entry\.lock: codes 11 \(held\), 5 \(failure\) give one report')
	r = t.spec('faults', f + '/clean.json', '{"base": "${f}/fixed", "head": "${f}/fixed", "cmd": "{bin} {root}", "work": "${f}/work_clean",
  ${setup}, "faults": [{"call": "fcntl", "object": "cache/.entry.lock", "codes": [11, 13], "meanings": {"held": [11, 13]}}]}')
	t.expect_exit('faults-clean', 0, r)
	t.has('faults-clean', r.out, r'^\| fcntl \| cache/\.entry\.lock \| 13 .*\| 1 hits, exit 0, keeps cache/entry, cache/entry/data; creates cache/busy \| same \|$')
	t.has('faults-clean', r.out, r'^\(none\)$')

	// A shim that cc cannot build stops the run.
	fake := f + '/fake_cc'
	os.mkdir_all(fake) or { t.stop('cannot make ${fake}: ${err}') }
	t.put(fake + '/cc', '#!/bin/sh\necho fake cc refuses >&2\nexit 1\n')
	os.chmod(fake + '/cc', 0o755) or { t.stop('cannot chmod the fake cc: ${err}') }
	t.put(f + '/no_cc.json', '{"base": "${f}/base", "head": "${f}/head", "cmd": "{bin} {root}", "work": "${f}/work_no_cc",
  ${setup}, "faults": [${locking}]}\n')
	r = run(t.tmp, [t.probe, 'faults', f + '/no_cc.json'], env_with({
		'PATH': fake + ':' + os.getenv('PATH')
	}), probe_limit)
	t.expect_exit('faults-no-cc', 2, r)
	t.has('faults-no-cc', r.out, r'cannot build the fault shim with cc \(exit 1\)')
	t.has('faults-no-cc', r.out, 'fake cc refuses')

	// A shim source that cannot be written stops the run: a folder holds its name.
	os.mkdir_all(f + '/work_no_src/vprobe_faults.c') or { t.stop('cannot make work_no_src: ${err}') }
	t.put(f + '/work_no_src/.vprobe-work', '')
	r = t.spec('faults', f + '/no_src.json', '{"base": "${f}/base", "head": "${f}/head", "cmd": "{bin} {root}", "work": "${f}/work_no_src",
  ${setup}, "faults": [${locking}]}')
	t.expect_exit('faults-no-src', 2, r)
	t.has('faults-no-src', r.out, r'cannot write .*/work_no_src/vprobe_faults\.c')

	// A spec file that is not there stops the run.
	r = t.probe(['faults', f + '/no_such_spec.json'])
	t.expect_exit('faults-no-spec', 2, r)
	t.has('faults-no-spec', r.out, r'cannot read .*/no_such_spec\.json')

	// Each check of the spec is made for every fault and every code, wherever it stands.
	good := '{"call": "fcntl", "object": "cache/.entry.lock", "codes": [11], "meanings": {"held": [11]}}'
	bin := '"base": "${f}/base", "head": "${f}/head", "cmd": "{bin} {root}"'
	refusals := [
		['no-base', '"head": "${f}/head", "cmd": "c", "faults": [${good}]',
			'faults needs base, head and cmd'],
		['no-head', '"base": "${f}/base", "cmd": "c", "faults": [${good}]',
			'faults needs base, head and cmd'],
		['no-cmd', '"base": "${f}/base", "head": "${f}/head", "faults": [${good}]',
			'faults needs base, head and cmd'],
		['bad-second',
			'${bin}, "faults": [${good}, {"call": "read", "object": "x", "codes": [11], "meanings": {"held": [11]}}]',
			'unknown call `read`'],
		['bad-first',
			'${bin}, "faults": [{"call": "read", "object": "x", "codes": [11], "meanings": {"held": [11]}}, ${good}]',
			'unknown call `read`'],
		// With two bad faults the first one in the spec is named.
		['two-bad',
			'${bin}, "faults": [{"call": "read", "object": "x", "codes": [11], "meanings": {"held": [11]}}, {"call": "write", "object": "x", "codes": [11], "meanings": {"held": [11]}}]',
			'unknown call `read`'],
		['empty-object',
			'${bin}, "faults": [{"call": "fcntl", "object": "", "codes": [11], "meanings": {"held": [11]}}]',
			'must be a path under the tree'],
		['absolute-object',
			'${bin}, "faults": [{"call": "fcntl", "object": "/x", "codes": [11], "meanings": {"held": [11]}}]',
			'must be a path under the tree'],
		['dotdot-object',
			'${bin}, "faults": [{"call": "fcntl", "object": "a/../x", "codes": [11], "meanings": {"held": [11]}}]',
			'must be a path under the tree'],
		['code-0',
			'${bin}, "faults": [{"call": "fcntl", "object": "x", "codes": [0], "meanings": {"held": [0]}}]',
			'0 is not an error code'],
		['code-4096',
			'${bin}, "faults": [{"call": "fcntl", "object": "x", "codes": [4096], "meanings": {"held": [4096]}}]',
			'4096 is not an error code'],
		['unlabelled-first',
			'${bin}, "faults": [{"call": "fcntl", "object": "x", "codes": [5, 11], "meanings": {"held": [11]}}]',
			'code 5 must be under exactly one label'],
		['label-extra-last',
			'${bin}, "faults": [{"call": "fcntl", "object": "x", "codes": [11], "meanings": {"held": [11, 99]}}]',
			'names 99, which `codes` does not hold'],
		['label-extra-first',
			'${bin}, "faults": [{"call": "fcntl", "object": "x", "codes": [11], "meanings": {"held": [99, 11]}}]',
			'names 99, which `codes` does not hold'],
		// With two codes of one label not in `codes`, the first one in the label is named.
		['label-two-extra',
			'${bin}, "faults": [{"call": "fcntl", "object": "x", "codes": [11], "meanings": {"held": [11, 98, 99]}}]',
			'names 98, which `codes` does not hold'],
		['no-faults', '${bin}, "faults": []', 'faults needs at least one fault'],
		['no-codes',
			'${bin}, "faults": [{"call": "fcntl", "object": "x", "codes": [], "meanings": {}}]',
			'fcntl x: no codes'],
		['code-twice',
			'${bin}, "faults": [{"call": "fcntl", "object": "x", "codes": [11, 5, 11], "meanings": {"held": [11, 5]}}]',
			'code 11 is given twice'],
		['two-labels',
			'${bin}, "faults": [{"call": "fcntl", "object": "x", "codes": [11], "meanings": {"held": [11], "other": [11]}}]',
			'code 11 must be under exactly one label of `meanings`, it is under 2'],
	]
	for c in refusals {
		r = t.spec('faults', f + '/refuse_${c[0]}.json', '{' + c[1] + '}')
		t.expect_exit('faults-refuse-${c[0]}', 2, r)
		t.has('faults-refuse-${c[0]}', r.out, c[2])
	}
	r = t.spec('bogus', f + '/bogus.json', '{}')
	t.expect_exit('unknown-command', 2, r)
	t.has('unknown-command', r.out, '^usage: v run vprobe.v ')

	// A spec older than the head build says so.
	time.sleep(1100 * time.millisecond)
	built := run(f, ['cc', '-O2', '-DMODE=1', '-o', '${f}/head', '${f}/lock.c'], env_with({}),
		probe_limit)
	if built.rc != 0 {
		t.stop('cannot rebuild the faults program with cc:\n${built.out}')
	}
	r = t.probe(['faults', f + '/miss.json'])
	t.has('faults-stale', r.out, '^NOTE: the spec was last changed before the head build was made')
}

// faults_refused checks that faults stops with exit 2 where it does not run (not Linux).
fn (mut t T) faults_refused() {
	r := t.spec('faults', t.tmp + '/faults_refused.json', '{"base": "b", "head": "h", "cmd": "c",
  "faults": [{"call": "fcntl", "object": "x", "codes": [11], "meanings": {"held": [11]}}]}')
	t.expect_exit('faults-refused', 2, r)
	t.has('faults-refused', r.out, 'faults runs on Linux only')
}

// id_of asks `id` for the user id (`-u`) or group id (`-g`) of `account`.
fn id_of(flag string, account string) !string {
	r := run(repo, ['id', flag, account], env_with({}), 30 * time.second)
	if r.rc != 0 {
		return error('no such account')
	}
	return r.out.trim_space()
}

// root_cases runs a matrix spec in root mode with `uid`:`gid`, the ids of `account`, as the
// owner of the tree.
fn (mut t T) root_cases(account string, uid string, gid string) {
	x := t.tmp + '/x'
	os.mkdir_all(x + '/seen') or { t.stop('cannot make ${x}/seen') }
	// The account's commands write what they saw to `seen`.
	os.chmod(x + '/seen', 0o777) or { t.stop('cannot open ${x}/seen to the account') }
	// The same pair of builds as the matrix case: base removes everything in cache; head keeps
	// names ending in .keep and stops at a bare ".keep". Before each run record.sh notes who
	// runs it, who owns the file outside the place, and, for each folder object, who owns the
	// folder and who owns the file in it (not for a link, whose file is the folder's outside
	// the place).
	t.plant_readable('base.sh', x)
	t.plant_readable('head.sh', x)
	t.plant_readable('record.sh', x)
	t.put(x + '/root.json', '{"base": "${x}/base.sh", "head": "${x}/head.sh",
  "cmd": "sh ${x}/record.sh {root} ${x}; sh {bin} {root}",
  "setup": "mkdir -p {root}/cache && echo old > {root}/cache/old.txt", "user": "${account}",
  "places": ["private: cache"],
  "shapes": [{"at": "cache", "label": "private, name", "shape": "{name}.keep", "values": {"name": "x"}}]}\n')
	mut r := t.probe(['matrix', x + '/root.json', '--all'])
	t.expect_exit('root-matrix', 1, r)
	t.has('root-matrix', r.out, '^Accounts: user \\(${account}\\) and root')
	// Every kind was placed and run, the other account's and root's included.
	t.lacks('root-placed', r.out, 'not placed|NOT RUN')
	for kind in ['own_dir', 'other_file', 'other_dir', 'other_link_to_file', 'other_link_to_dir',
		'root_file', 'root_dir'] {
		t.has('root-kinds', r.out, '^\\| user \\| private \\| ${kind} \\|')
	}
	t.has('root-matrix', r.out, r'^\| user \| private, name \| own_file \| 0 removed \| 0 kept \| DIFF object: base removed, head kept \| cache/x.keep')
	t.has('root-matrix', r.out, r'^\| root \| private, name \| own_file \| 0 removed \| 0 kept \| DIFF object: base removed, head kept \| cache/x.keep')

	all := (os.ls(x + '/seen') or { []string{} }).map(text_of('${x}/seen/${it}')).join('\n')
	lines := all.split_into_lines()
	// The account's runs ran with its own ids; every other run is root's.
	own_ids := 'ids ${uid} ${gid}'
	t.has('root-ids', all, '^${own_ids}' + r'$')
	t.has('root-ids', all, r'^ids 0 0$')
	t.lacks('root-ids', lines.filter(it.starts_with('ids ') && it != own_ids && it != 'ids 0 0').join('\n'),
		'.')
	// The tree is the account's, down to the file outside the place.
	victim := 'victim ${uid}:${gid}'
	t.has('root-tree', all, '^${victim}' + r'$')
	t.lacks('root-tree', lines.filter(it.starts_with('victim') && it != victim).join('\n'),
		'.')
	// A folder object and the file in it have one owner.
	t.has('root-objects', all, '^child ')
	t.lacks('root-objects', lines.filter(it.fields().len > 2 && it.fields()[0] == 'child'
		&& it.fields()[1] != it.fields()[2]).join('\n'), '.')

	// Started as root, a spec must name the account, and not root itself.
	r = t.spec('matrix', x + '/no_user.json', text_of(x + '/root.json').replace('"user": "${account}",',
		''))
	t.expect_exit('root-no-user', 2, r)
	t.has('root-no-user', r.out, 'the spec needs "user"')
	r = t.spec('matrix', x + '/root_user.json', text_of(x + '/root.json').replace('"user": "${account}"',
		'"user": "root"'))
	t.expect_exit('root-user-root', 2, r)
	t.has('root-user-root', r.out, '"user" is root')

	// vprobe reads the account's ids with `id -u` and `id -g`. A fake `id` first on PATH gives one
	// wrong answer at a time, for the real account: each alone must stop the run. An answer is
	// "<exit code> <text>", and "-" prints nothing.
	t.put(x + '/fakeid/id', '#!/bin/sh
case "\$1" in -u) a="\$FAKE_U" ;; -g) a="\$FAKE_G" ;; *) exec /usr/bin/id "\$@" ;; esac
text="\${a#* }"
[ "\$text" = "-" ] || printf "%s\\n" "\$text"
exit "\${a%% *}"
')
	os.chmod(x + '/fakeid/id', 0o755) or { t.stop('cannot make ${x}/fakeid/id runnable') }
	for name, answers in {
		'id-u-fails':     ['1 ${uid}', '0 ${gid}']
		'id-g-fails':     ['0 ${uid}', '1 ${gid}']
		'id-u-empty':     ['0 -', '0 ${gid}']
		'id-g-empty':     ['0 ${uid}', '0 -']
		'id-u-not-digit': ['0 ${uid}x', '0 ${gid}']
		'id-g-not-digit': ['0 ${uid}', '0 ${gid}x']
	} {
		r = run(t.tmp, [t.probe, 'matrix', x + '/root.json'], env_with({
			'PATH':   x + '/fakeid:' + os.getenv('PATH')
			'FAKE_U': answers[0]
			'FAKE_G': answers[1]
		}), probe_limit)
		t.expect_exit(name, 2, r)
		t.has(name, r.out, 'no such user: ${account}')
	}
}

mut args := os.args[1..].clone()
root_mode := args.len > 0 && args[0] == '--root'
mut account := ''
mut uid := ''
mut gid := ''
if root_mode {
	if is_windows {
		println('run.vsh --root runs on Linux or WSL: root mode uses setpriv')
		exit(2)
	}
	if os.getuid() != 0 {
		println('run.vsh --root runs as root; see its header')
		exit(2)
	}
	account = args[1] or { '' }
	uid = id_of('-u', account) or {
		println("usage: run.vsh --root <account> [v]: no such account '${account}'")
		exit(2)
	}
	gid = id_of('-g', account) or { '' }
	if uid == '0' {
		println('the account must not be root')
		exit(2)
	}
	args = args#[2..].clone()
}
mut t := T{}
named := if args.len > 0 { args[0] } else { os.getenv_opt('DETECT_V') or { 'v' } }
t.vexe = os.find_abs_path_of_executable(named) or {
	println('no V compiler: ${named} is not a program')
	exit(2)
}
os.setenv('V_C_ERROR_BUG_REPORT_DISABLED', '1', true)
temp := os.getenv('TMPDIR')
parent := if temp != '' { temp } else { os.temp_dir() }
mode_name := if root_mode { 'vprobe-rootselftest' } else { 'vprobe-selftest' }
t.tmp = '${parent}/${mode_name}.${os.getpid()}.${rand.hex(8)}'.replace('\\', '/')
os.mkdir(t.tmp, mode: 0o700) or {
	println('cannot make the scratch folder ${t.tmp}')
	exit(2)
}
// vprobe compares a command with the tree's resolved path, and a link to the tree is not seen
// (names_path). macOS's default TMPDIR is under /var, a link to /private/var, so every path the
// cases write starts from the resolved folder.
t.tmp = os.real_path(t.tmp).replace('\\', '/')
if root_mode {
	// The account runs the spec's scripts from here and writes what it saw to `seen`.
	os.chmod(t.tmp, 0o755) or { t.stop('cannot open ${t.tmp} to the account') }
}
t.probe = t.tmp + if is_windows { '/vprobe.exe' } else { '/vprobe' }
if !t.build(repo + '/probes/vprobe.v', t.probe) {
	println('FAIL: probes/vprobe.v does not build')
	os.rmdir_all(t.tmp) or {}
	exit(1)
}
if root_mode {
	t.root_cases(account, uid, gid)
	os.rmdir_all(t.tmp) or {}
	println('vprobe root self-test: ${t.cases - t.fails}/${t.cases} checks passed')
	exit(if t.fails == 0 { 0 } else { 1 })
}
t.sibling_files()
t.controls()
if is_windows {
	t.red_case()
	t.place_case()
	t.list_cases()
	t.sibling_cases()
	t.faults_refused()
	println('not run on Windows: the cases whose tests and builds are shell scripts (mutate but for red, in place and the three lists, matrix, race, trace, asm), the run of the append and first-entry mutants, and faults but for its refusal')
} else {
	// The same probe with a 3 s time limit, for the case of a test that never ends.
	source := text_of(repo + '/probes/vprobe.v').replace('\r\n', '\n')
	short_source := source.replace('\nconst limit_secs = 600\n', '\nconst limit_secs = 3\n')
	t.put(t.tmp + '/vprobe_short.v', short_source)
	t.short = t.tmp + '/vprobe_short'
	if short_source == source || !t.build(t.tmp + '/vprobe_short.v', t.short) {
		println('FAIL: cannot build probes/vprobe.v with a 3 s limit (is it still `const limit_secs = 600`?)')
		os.rmdir_all(t.tmp) or {}
		exit(1)
	}
	t.mutate_cases()
	t.tree_cases()
	t.gap_cases()
	t.verdict_cases()
	t.red_case()
	t.place_case()
	t.list_cases()
	t.matrix_cases()
	t.race_cases()
	t.trace_case()
	t.sibling_cases()
	t.asm_case()
	if os.user_os() == 'linux' {
		t.faults_cases()
	} else {
		t.faults_refused()
	}
}
os.rmdir_all(t.tmp) or {}
println('vprobe self-test: ${t.cases - t.fails}/${t.cases} checks passed')
if t.fails > 0 {
	exit(1)
}
