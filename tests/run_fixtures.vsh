#!/usr/bin/env -S v

// run_fixtures.vsh: the Phase-R fixture suite for every detector in detectors/.
//
// Each detector has tests/<detector-name>/known_bad/<case>/ and known_good/<case>/
// directories. A case directory is a miniature working tree: the suite starts the
// detector in it (or in a throwaway git repo built from it) and checks the exit code:
// 1 for known_bad, 0 for known_good. A detector replaced by a no-op (always exit 0)
// therefore FAILS on every known_bad case.
//
// Per-case control files (all optional):
//   args        one detector argument per line. Default: every regular file in the
//               case dir (sorted), relative to the case dir. An EMPTY args file means
//               "no arguments" (for detectors with a hardcoded target path).
//   needs_git   build a throwaway git repo: `master` has an empty baseline commit,
//               branch `feature` adds the case files.
//   expect_rc   override the expected exit code (default 1 for known_bad, 0 for
//               known_good). Use for enumerate-and-verify tools that never exit 1.
//   expect_out  a pattern that some line of the detector's stdout or stderr must match
//               (known_bad) or that no line may match (known_good). It is read by V's
//               regex.pcre, one line at a time; a POSIX class such as [[:space:]] fails
//               the case, because that module reads it as no match.
//   expect_stdout  the same as expect_out, read on the detector's stdout alone.
//   expect_stderr  the same as expect_out, read on the detector's stderr alone.
//
// A case whose output has a line starting `V panic: ` fails, whatever its exit code: a V
// program that panics exits 1, the code for "flagged" (rev 152).
//
// Usage: v tests/run_fixtures.vsh [detector-name ...]
//   No args: run every fixtured detector, fail for any detectors/detect_*.v that has neither
//   a tests/ dir nor a row in tests/UNFIXTURED.md or that calls git, and run the smoke checks
//   of detectors/run_detectors.v on throwaway repos. The smoke checks plant shell scripts and
//   use links, a FIFO and file modes, so on Windows they are left out and the run says so; what
//   the runner does there in its own way (windows_cases) is checked instead.
//   FIXTURE_SMOKE_ONLY=1 with no args: skip the per-detector cases.
//   A run with no args also checks, on every platform, how the environment of the programs it
//   starts is made (env_names).
//   It also fails when none of its platform's checks failed and the number that passed is not
//   windows_rows or unix_rows (one fewer for root), as when they end early.
//   VERBOSE=1 prints every case that passes; FIXTURE_TIMEOUT is the limit per case in
//   seconds (60); FIXTURE_WORK names the scratch folder, which is removed at the end.
// The compiler for the detectors is $DETECT_V, else `v` on PATH.
// Exit: 0 all green, 1 any failure, 2 the scratch folder cannot be made.
import os
import time
import crypto.sha256
import regex.pcre

const here = os.real_path(@DIR).replace('\\', '/')
const root = os.dir(here)
// The plugin list the runner is given: a path with no file, so no add-on plugin detector runs.
const no_plugins = here + '/no_plugins_in_the_fixture_suite.json'
const is_windows = os.user_os() == 'windows'
const control_files = ['args', 'needs_git', 'expect_rc', 'expect_out', 'expect_stdout', 'expect_stderr']
const git_as = ['-c', 'user.name=fixture', '-c', 'user.email=f@x', '-c', 'commit.gpgsign=false']
const flag_lp = r'FLAG\] detect_lenient_parse'
const docs_flag = r'FLAG\] detect_external_behavior_claims\.v +RESULT: 1 new'
const docs_line = r'\| +line 2: Docs line added on feature\.'
const wt_flag = r'FLAG\] detect_external_behavior_claims\.v +RESULT: 2 new'
const noarg_count = r'run_detectors: 5 target file\(s\), base '
const docs_at_ok = r'\[ OK \] detect_external_behavior_claims\.v'
// The rows windows_cases and smoke_checks each add to the passed total when none fails: change
// the number with the rows, here and in missing_rows of tests/fixture_suite/run.vsh, where root
// has its own. Root reads a file with no read permission, so smoke_checks has one row fewer for it.
const windows_rows = 11
const unix_rows = 153

struct Ran {
	rc     int
	out    string // stdout followed by stderr, or the suite's message when there is no program
	stdout string
	stderr string
}

// Runner is how a smoke check starts the batch runner: the program and its leading
// arguments, the environment variables set for it, whether it runs with no DETECT_V, and the
// folder below the repo it starts in.
struct Runner {
	cmd  []string
	env  map[string]string
	bare bool
	sub  string
}

struct Suite {
mut:
	pass     int
	fail     int
	skip     int
	failures []string
	work     string
	vexe     string
	vid      string
	r        string
	runner   Runner
	verbose  bool
	limit    time.Duration
	limit_s  int
}

// stderr_of reads the stderr of `p` to its end.
fn stderr_of(mut p os.Process) string {
	return p.stderr_slurp()
}

// stdout_of reads the stdout of `p` to its end.
fn stdout_of(mut p os.Process) string {
	return p.stdout_slurp()
}

// drop removes the variable `name`, given in upper case, from `env`. With `any_case` every
// spelling of it goes: Windows reads `Path` and `PATH` as one name, and a program started with
// both entries could read the one that was to be replaced.
fn drop(mut env map[string]string, name string, any_case bool) {
	for old in env.keys() {
		if old == name || (any_case && old.to_upper() == name) {
			env.delete(old)
		}
	}
}

// base_env_of is `parent` without the two variables that would point git at another
// repository than the folder a case starts in, and with REVIEW_TOOLS_PLUGINS_FILE, in any
// spelling, replaced by a path with no file, so that no add-on plugin detector runs.
fn base_env_of(parent map[string]string, any_case bool) map[string]string {
	mut env := parent.clone()
	drop(mut env, 'GIT_DIR', any_case)
	drop(mut env, 'GIT_WORK_TREE', any_case)
	// The user's add-on plugin detectors would change the counts the smoke checks expect.
	drop(mut env, 'REVIEW_TOOLS_PLUGINS_FILE', any_case)
	env['REVIEW_TOOLS_PLUGINS_FILE'] = no_plugins
	return env
}

// base_env is base_env_of this run's environment.
fn base_env() map[string]string {
	return base_env_of(os.environ(), is_windows)
}

// run starts `cmd` in `dir` with `env` and returns its exit code, its stdout followed by its
// stderr, and each of the two alone. A program still running after `limit` is ended and its code
// is then 124. A program that is not there gives 127.
fn run(dir string, cmd []string, env map[string]string, limit time.Duration) Ran {
	// A bare name is looked up on PATH; a path is taken as it is given.
	exe := os.find_abs_path_of_executable(cmd[0]) or { '' }
	if !os.is_file(exe) {
		message := '${cmd[0]}: no such program'
		return Ran{
			rc:  127
			out: message
		}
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
	return Ran{code, out + errs, out, errs}
}

// lines_of gives the lines of `out`, and one empty line for an empty output.
fn lines_of(out string) []string {
	lines := out.split_into_lines()
	return if lines.len == 0 { [''] } else { lines }
}

// any_line says whether some line of `out` matches `pattern`. It fails for a pattern with a
// POSIX class, which regex.pcre would read as no match, and for one that does not compile.
fn any_line(pattern string, out string) !bool {
	if pattern.contains('[[:') {
		return error('the pattern has a POSIX class ([[:name:]]), which regex.pcre does not read')
	}
	re := pcre.compile(pattern) or {
		return error('the pattern does not compile: ${err.msg()}')
	}
	return lines_of(out).any(found(re, it))
}

// found says whether `re` matches somewhere in `line`.
fn found(re &pcre.Regex, line string) bool {
	re.find(line) or { return false }
	return true
}

// show prints the first `n` lines of `out` under a failed case.
fn show(out string, n int) {
	lines := lines_of(out)
	for i, line in lines {
		if i >= n {
			break
		}
		println('         | ${line}')
	}
}

// case_files lists the regular files below `dir` that are no control file, as full paths
// with forward slashes, sorted.
fn case_files(dir string) []string {
	mut files := []string{}
	names := os.ls(dir) or { return files }
	for name in names {
		path := '${dir}/${name}'
		// Not followed: a link is neither a folder to enter nor a regular file.
		kind := (os.lstat(path) or { continue }).get_filetype()
		if kind == .directory {
			files << case_files(path)
		} else if kind == .regular && name !in control_files {
			files << path
		}
	}
	files.sort()
	return files
}

// git runs git in `dir` and says whether it succeeded.
fn git(dir string, args []string) bool {
	mut cmd := ['git']
	cmd << args
	return run(dir, cmd, base_env(), 60 * time.second).rc == 0
}

// commit_all commits everything in `dir` under the message `msg`.
fn commit_all(dir string, msg string) bool {
	mut commit := git_as.clone()
	commit << ['commit', '-q', '-m', msg]
	return git(dir, ['add', '-A']) && git(dir, commit)
}

// put writes `text` to `path`, making its folder, and says whether that worked.
fn put(path string, text string) bool {
	os.mkdir_all(os.dir(path)) or { return false }
	os.write_file(path, text) or { return false }
	return true
}

// add appends `text` to the file `path` and says whether that worked.
fn add(path string, text string) bool {
	old := os.read_file(path) or { return false }
	return put(path, old + text)
}

// copy_to copies the file `from` to `to`, making the folder of `to`.
fn copy_to(from string, to string) bool {
	os.mkdir_all(os.dir(to)) or { return false }
	os.cp(from, to) or { return false }
	return true
}

fn (mut s Suite) ok(name string, detail string) {
	s.pass++
	if s.verbose {
		println('  [ OK ] ${name}${detail}')
	}
}

fn (mut s Suite) bad(name string, why string) {
	s.fail++
	s.failures << '${name}: ${why}'
	println('  [FAIL] ${name}: ${why}')
}

// fixture_repo builds the throwaway git repo of a `needs_git` case in `cwd`: an empty commit
// on master, then the case's files on branch feature.
fn fixture_repo(case_dir string, cwd string) bool {
	os.rmdir_all(cwd) or {}
	os.mkdir_all(cwd) or { return false }
	mut empty := git_as.clone()
	empty << ['commit', '-q', '--allow-empty', '-m', 'base']
	if !git(cwd, ['init', '-q', '-b', 'master', '.']) || !git(cwd, empty)
		|| !git(cwd, ['checkout', '-q', '-b', 'feature']) {
		return false
	}
	os.cp_all(case_dir, cwd, true) or { return false }
	for name in control_files {
		os.rm(os.join_path(cwd, name)) or {}
	}
	return commit_all(cwd, 'feature')
}

// run_case runs one case of `det` through the built detector `bin` and records the result.
fn (mut s Suite) run_case(det string, kind string, case_dir string, bin string) {
	name := '${det}/${kind}/${os.base(case_dir)} [v]'
	mut expect_rc := if kind == 'known_good' { 0 } else { 1 }
	rc_file := os.join_path(case_dir, 'expect_rc')
	if os.is_file(rc_file) {
		text := (os.read_file(rc_file) or { '' }).replace_each([' ', '', '\t', '', '\r', '', '\n',
			''])
		if text == '' || text.bytes().any(!it.is_digit()) {
			s.bad(name, 'expect_rc is not a number: "${text}"')
			return
		}
		expect_rc = text.int()
	}

	mut args := []string{}
	args_file := os.join_path(case_dir, 'args')
	if os.is_file(args_file) {
		for line in os.read_lines(args_file) or { []string{} } {
			if line != '' {
				args << line
			}
		}
	} else {
		for f in case_files(case_dir) {
			args << f[case_dir.len + 1..]
		}
		// Contract check: the batch runner passes the base-revision copy as the second
		// argument and a detector must never scan it. For a known_good case the decoy is the
		// detector's first known_bad file (full path), so a detector that treats it as a
		// target flips to exit 1 and fails the case; for a known_bad case it is the empty
		// string, the "no base copy" form.
		if args.len == 1 {
			mut decoy := ''
			if kind == 'known_good' {
				bad_files := case_files('${here}/${det}/known_bad')
				if bad_files.len > 0 {
					decoy = bad_files[0]
				}
			}
			args << decoy
		}
	}

	// Working directory: the case dir, or a throwaway git repo built from it.
	mut cwd := case_dir
	if os.is_file(os.join_path(case_dir, 'needs_git')) {
		cwd = '${s.work}/${det}-${kind}-${os.base(case_dir)}'
		if !fixture_repo(case_dir, cwd) {
			s.fail++
			s.failures << '${name}: could not build fixture git repo'
			return
		}
	}

	mut cmd := [bin]
	cmd << args
	ran := run(cwd, cmd, base_env(), s.limit)
	mut why := []string{}
	if ran.rc == 124 {
		why << 'timed out after ${s.limit_s}s'
	} else if ran.rc != expect_rc {
		why << 'exit ${ran.rc}, expected ${expect_rc}'
	}
	// A V program that panics exits 1, the code a detector uses for "flagged", so a known_bad
	// case would pass on a crash; a panic fails every case, whatever it was expected to exit.
	if lines_of(ran.out).any(it.starts_with('V panic: ')) {
		why << 'the detector panicked'
	}
	for control, output in {
		'expect_out':    ran.out
		'expect_stdout': ran.stdout
		'expect_stderr': ran.stderr
	} {
		file := os.join_path(case_dir, control)
		pattern := if os.is_file(file) { os.read_file(file) or { '' } } else { '' }
			.trim_right('\r\n')
		if pattern == '' {
			continue
		}
		label := if control == 'expect_out' { 'output' } else { control.all_after('_') }
		if hit := any_line(pattern, output) {
			if kind == 'known_bad' && !hit {
				why << '${label} did not match /${pattern}/'
			}
			if kind != 'known_bad' && hit {
				why << '${label} matched /${pattern}/ but should not'
			}
		} else {
			why << '${control}: ${err.msg()}'
		}
	}
	if why.len == 0 {
		s.ok(name, ' (exit ${ran.rc})')
	} else {
		s.bad(name, why.join('; '))
		show(ran.out, 30)
	}
}

// build compiles the V file `src` to `bin` with the suite's compiler and returns the
// compiler's exit code and output.
fn (s &Suite) build(src string, bin string) Ran {
	return run(root, [s.vexe, '-o', bin, src], base_env(), 10 * time.minute)
}

// bin_of names the built program `stem` in the scratch folder.
fn (s &Suite) bin_of(stem string) string {
	return '${s.work}/bin/${stem}' + if is_windows { '.exe' } else { '' }
}

// detector_cases runs every case of the detector `det`.
fn (mut s Suite) detector_cases(det string) {
	d := '${here}/${det}'
	if !os.is_dir(d) {
		s.bad(det, 'no tests/${det}/ directory')
		return
	}
	mut bin := ''
	src := '${root}/detectors/${det}.v'
	if os.is_file(src) {
		if s.vexe == '' {
			println('  [SKIP] ${det} [v]: no V compiler (set DETECT_V or put v on PATH)')
			s.skip++
		} else {
			built := s.build(src, s.bin_of(det))
			if built.rc == 0 {
				bin = s.bin_of(det)
			} else {
				s.bad('${det} [v]', 'does not compile')
				show(built.out, 15)
			}
		}
	}
	if bin == '' {
		s.bad(det, 'no implementation found')
		return
	}
	mut nbad := 0
	for kind in ['known_bad', 'known_good'] {
		mut cases := os.ls('${d}/${kind}') or { continue }
		cases.sort()
		for c in cases {
			case_dir := '${d}/${kind}/${c}'
			if !os.is_dir(case_dir) {
				continue
			}
			if kind == 'known_bad' {
				nbad++
			}
			s.run_case(det, kind, case_dir, bin)
		}
	}
	if nbad == 0 {
		s.bad(det, 'no known_bad case (a no-op detector would pass)')
	}
}

// detector_sources lists detectors/detect_*.v, sorted.
fn detector_sources() []string {
	mut names := (os.ls('${root}/detectors') or { []string{} }).filter(it.starts_with('detect_')
		&& it.ends_with('.v'))
	names.sort()
	return names
}

// coverage fails every detector on disk that is neither fixtured nor listed in
// tests/UNFIXTURED.md, and every detector that calls git: the batch runner owns git.
fn (mut s Suite) coverage() {
	unfixtured := os.read_file('${here}/UNFIXTURED.md') or { '' }
	for name in detector_sources() {
		stem := name.all_before_last('.')
		if !os.is_dir('${here}/${stem}') && !unfixtured.contains('| `${name}` |') {
			s.bad(name, 'not fixtured and not listed in tests/UNFIXTURED.md')
		}
	}
	for name in detector_sources() {
		text := os.read_file('${root}/detectors/${name}') or { '' }
		if any_line(r'^[^#/]*\bgit\b', text) or { false } {
			s.bad(name, 'calls git (the runner owns all git access)')
		}
	}
}

// env_over is the environment of a smoke check's runner, made from `base`. DETECT_V from `base`
// is replaced by the suite's own compiler, or left out for a bare runner. Then `r.env` is set,
// and what it names wins. The names in `r.env` are in upper case.
fn (s &Suite) env_over(base map[string]string, r Runner, any_case bool) map[string]string {
	mut env := base.clone()
	drop(mut env, 'DETECT_V', any_case)
	if !r.bare {
		env['DETECT_V'] = s.vexe
	}
	for name, value in r.env {
		drop(mut env, name, any_case)
		env[name] = value
	}
	return env
}

// env_of is env_over this run's environment.
fn (s &Suite) env_of(r Runner) map[string]string {
	return s.env_over(base_env(), r, is_windows)
}

// entries gives the variables of `env` that are `name` in any spelling, as `name=value`,
// sorted and on one line.
fn entries(env map[string]string, name string) string {
	mut hits := env.keys().filter(it.to_upper() == name).map('${it}=${env[it]}')
	hits.sort()
	return hits.join(' ')
}

// env_row fails the row `label` of env_names when `got` is not `wanted`. A row that passes is not
// counted, like a check of coverage, so env_names adds nothing to the passed total of a run.
fn (mut s Suite) env_row(label string, got string, wanted string) {
	if got != wanted {
		s.bad(label, "got '${got}', wanted '${wanted}'")
	} else if s.verbose {
		println('  [ OK ] ${label}')
	}
}

// env_names checks that a variable the suite removes or sets is left in no other spelling where
// names are read without regard to case, and that elsewhere another spelling, a variable of its
// own there, is kept. The rows on a made-up parent run on every platform. The last ones set
// real variables and call what the suite calls, so they see which of the two the platform gets.
fn (mut s Suite) env_names() {
	removed_names := ['GIT_DIR', 'GIT_WORK_TREE', 'DETECT_V']
	set_names := ['XDG_CACHE_HOME', 'TMPDIR', 'PATH', 'DET_CHILD', 'DET_MODE']
	mut set_here := map[string]string{}
	for name in set_names {
		set_here[name] = 'own'
	}
	plain := Runner{
		env: set_here
	}
	bare := Runner{
		bare: true
	}
	other := {
		'git_dir':        'p'
		'Git_Work_Tree':  'p'
		'detect_v':       'p'
		'xdg_cache_home': 'p'
		'TmpDir':         'p'
		'Path':           'p'
		'det_child':      'p'
		'det_mode':       'p'
	}
	// Where case does not matter.
	cleared := base_env_of(other, true)
	s.env_row('env-names/any-case/git-dir-is-removed', entries(cleared, 'GIT_DIR'), '')
	s.env_row('env-names/any-case/git-work-tree-is-removed', entries(cleared, 'GIT_WORK_TREE'), '')
	s.env_row('env-names/any-case/plugins-file-is-the-suites-only', entries(base_env_of({
		'review_tools_plugins_file': 'p'
	}, true), 'REVIEW_TOOLS_PLUGINS_FILE'), 'REVIEW_TOOLS_PLUGINS_FILE=${no_plugins}')
	env := s.env_over(other, plain, true)
	s.env_row('env-names/any-case/detect-v-is-the-suites-only', entries(env, 'DETECT_V'), 'DETECT_V=${s.vexe}')
	s.env_row('env-names/any-case/a-bare-runner-has-no-detect-v', entries(s.env_over(other, bare, true),
		'DETECT_V'), '')
	for name in set_names {
		s.env_row('env-names/any-case/${name}-is-there-once', entries(env, name), '${name}=own')
	}
	// Where it does: another spelling stays, and the exact name goes.
	kept := s.env_over(base_env_of(other, false), plain, false)
	s.env_row('env-names/exact-case/git-dir-spelling-is-kept', entries(kept, 'GIT_DIR'), 'git_dir=p')
	s.env_row('env-names/exact-case/git-work-tree-spelling-is-kept', entries(kept, 'GIT_WORK_TREE'),
		'Git_Work_Tree=p')
	s.env_row('env-names/exact-case/detect-v-spelling-is-kept', entries(kept, 'DETECT_V'), 'DETECT_V=${s.vexe} detect_v=p')
	s.env_row('env-names/exact-case/a-set-name-leaves-the-other', entries(kept, 'PATH'), 'PATH=own Path=p')
	exact := {
		'GIT_DIR':       'p'
		'GIT_WORK_TREE': 'p'
		'DETECT_V':      'p'
	}
	gone := s.env_over(base_env_of(exact, false), bare, false)
	for name in removed_names {
		s.env_row('env-names/exact-case/${name}-is-removed', entries(gone, name), '')
	}
	// What the suite calls. Windows keeps the spelling of a variable that is already set, so
	// each is unset first.
	real_names := removed_names.map(it.to_lower())
	for name in real_names {
		os.unsetenv(name)
		os.setenv(name, 'p', true)
	}
	now := os.environ()
	s.env_row('env-names/real/the-lower-case-names-are-set', real_names.filter(it in now).join(' '),
		real_names.join(' '))
	real := s.env_of(bare)
	for name in real_names {
		s.env_row('env-names/real/${name}', (name in real).str(), (!is_windows).str())
		os.unsetenv(name)
	}
}

// smoke starts the runner with `args` in the current repo and passes when it exits `want`
// and some line of its output matches `re`.
fn (mut s Suite) smoke(label string, want int, re string, args []string) {
	mut cmd := s.runner.cmd.clone()
	cmd << args
	start := if s.runner.sub == '' { s.r } else { '${s.r}/${s.runner.sub}' }
	ran := run(start, cmd, s.env_of(s.runner), s.limit)
	hit := any_line(re, ran.out) or { false }
	if ran.rc == want && hit {
		s.ok('runner-smoke/${label}', ' (exit ${ran.rc})')
	} else {
		s.bad('runner-smoke/${label}', 'exit ${ran.rc}, expected ${want} and /${re}/')
		show(ran.out, 20)
	}
}

// check_eq passes when `got` is `wanted`.
fn (mut s Suite) check_eq(label string, got string, wanted string) {
	if got == wanted {
		s.ok('runner-smoke/${label}', '')
	} else {
		s.bad('runner-smoke/${label}', "got '${got}', wanted '${wanted}'")
	}
}

// with gives the plain runner with `env` set for it.
fn (s &Suite) with(saved Runner, env map[string]string) Runner {
	return Runner{
		cmd: saved.cmd
		env: env
	}
}

// mkwrap writes `file`, a compiler of its own content that logs "<tag> <what it builds>" to
// `log` and runs the real one.
fn (mut s Suite) mkwrap(file string, tag string, log string) {
	text := '#!/bin/sh\n# compiler ${tag}\nfor a; do :; done\necho "${tag} ' +
		r'$(basename "$a" .v)' + '" >> "${log}"\nexec "${s.vexe}" ' + r'"$@"' + '\n'
	if !put(file, text) {
		s.bad('runner-smoke', 'could not write the compiler wrapper ${file}')
		return
	}
	os.chmod(file, 0o755) or { s.bad('runner-smoke', 'could not chmod ${file}') }
}

// log_of gives the lines of a mkwrap log, one per build, on one line.
fn log_of(log string) string {
	return (os.read_lines(log) or { []string{} }).map(it + ';').join('')
}

// path_without gives a PATH of one folder: links to every entry of the folders of `path`
// that is not called `name`. Of two entries with one name the earlier folder's is kept, as a
// lookup on `path` would take it.
fn (s &Suite) path_without(name string, path string) string {
	out := '${s.work}/without-${name}'
	os.mkdir_all(out) or {}
	for d in path.split(':') {
		for entry in os.ls(d) or { []string{} } {
			if entry != name {
				os.symlink('${d}/${entry}', '${out}/${entry}') or {}
			}
		}
	}
	return out
}

// plant writes an executable named as the runner names its cached build of `source`, so a
// case can see whether the runner runs it. The old file is removed first: one that was just
// run cannot be rewritten in place. A plant that fails is a failure, never a silently real
// build.
fn (mut s Suite) plant(dir string, stem string, source string, line string) {
	f := s.cached_build(dir, stem, source) or {
		s.bad('runner-smoke', 'could not plant: cannot read ${source}')
		return
	}
	os.rm(f) or {}
	if !put(f, '#!/bin/sh\n${line}\n') {
		s.bad('runner-smoke', 'could not plant ${f}')
		return
	}
	os.chmod(f, 0o755) or { s.bad('runner-smoke', 'could not plant ${f}') }
}

// cached_build gives the path below `dir` that the runner gives its build of `source`, without
// the `.exe` it has on Windows; none when `source` cannot be read.
fn (s &Suite) cached_build(dir string, stem string, source string) ?string {
	mut keyed := os.read_bytes(source) or { return none }
	keyed << '\n${s.vid}'.bytes()
	return '${dir}/${stem}-${sha256.sum(keyed).hex()[..16]}'
}

// count_of counts the entries of `dir` whose name starts with `prefix`.
fn count_of(dir string, prefix string) int {
	return (os.ls(dir) or { []string{} }).filter(it.starts_with(prefix)).len
}

// smoke_repos builds the three throwaway repos of the smoke checks. The main one: master
// holds the known_good lenient-parse fixture, feature the known_bad one; doc/docs.md has one
// line on master and one more on feature; doc/aa.md and doc/wt.md gain lines in the working
// tree only, notes.txt is a changed file of no target kind, and tools/parse.vsh, a V script
// added on feature, holds the known_bad lenient-parse text; vlib/h2a and vlib/h2b each
// hold the arm-parity known_bad pair and a file that sorts before it. Two more repos have no
// master: one has main, the other only trunk and feature and an origin/HEAD that names
// origin/trunk. The repo of --base is base_repo's.
fn (s &Suite) smoke_repos() bool {
	if !s.base_repo() {
		return false
	}
	r := '${s.work}/runner-smoke'
	m := '${s.work}/runner-smoke-main'
	o := '${s.work}/runner-smoke-origin'
	lp := '${here}/detect_lenient_parse'
	return fresh(r) && fresh(m) && fresh(o) && git(r, ['init', '-q', '-b', 'master', '.'])
		&& copy_to('${lp}/known_good/guarded/parse.v', '${r}/vlib/x/parse.v')
		&& put('${r}/doc/docs.md', 'Docs line written on master.\n')
		&& put('${r}/doc/wt.md', 'Working-tree docs line written on master.\n')
		&& put('${r}/doc/aa.md', 'Second working-tree docs file, written on master.\n')
		&& arm_folder('${r}/vlib/h2a') && arm_folder('${r}/vlib/h2b') && commit_all(r, 'base')
		&& git(r, ['checkout', '-q', '-b', 'feature'])
		&& copy_to('${lp}/known_bad/unguarded/parse.v', '${r}/vlib/x/parse.v')
		&& add('${r}/doc/docs.md', 'Docs line added on feature.\n')
		&& put('${r}/notes.txt', 'Not a target kind, added on feature.\n')
		&& copy_to('${lp}/known_bad/unguarded/parse.v', '${r}/tools/parse.vsh')
		&& commit_all(r, 'feature')
		&& add('${r}/doc/wt.md', 'Working-tree line one, uncommitted.\nWorking-tree line two, uncommitted.\n')
		&& add('${r}/doc/aa.md', 'Aa line one.\nAa line two.\nAa line three.\n')
		&& git(m, ['init', '-q', '-b', 'main', '.'])
		&& put('${m}/doc/docs.md', 'Docs line written on main.\n') && commit_all(m, 'base')
		&& git(m, ['checkout', '-q', '-b', 'feature'])
		&& add('${m}/doc/docs.md', 'Docs line added on feature.\n') && commit_all(m, 'feature')
		&& git(o, ['init', '-q', '-b', 'trunk', '.'])
		&& put('${o}/doc/docs.md', 'Docs line written on trunk.\n') && commit_all(o, 'base')
		&& git(o, ['update-ref', 'refs/remotes/origin/trunk', 'HEAD'])
		&& git(o, ['symbolic-ref', 'refs/remotes/origin/HEAD', 'refs/remotes/origin/trunk'])
		&& git(o, ['checkout', '-q', '-b', 'feature'])
		&& add('${o}/doc/docs.md', 'Docs line added on feature.\n') && commit_all(o, 'feature')
}

// base_repo builds the repo of the --base checks. main holds first.v and then unpushed.v,
// with `pushed` at the first of the two. `moved` is first.v plus merged.v, as a remote's main
// that the local one is behind, and feature, cut from it, adds mine.v. `unrelated` shares no
// history with them. HEAD is left on feature.
fn (s &Suite) base_repo() bool {
	b := '${s.work}/runner-smoke-base'
	return fresh(b) && git(b, ['init', '-q', '-b', 'main', '.'])
		&& put('${b}/first.v', 'module x\n') && commit_all(b, 'first')
		&& git(b, ['branch', 'pushed'])
		&& git(b, ['checkout', '-q', '-b', 'moved'])
		&& put('${b}/merged.v', 'module x\n') && commit_all(b, 'merged')
		&& git(b, ['checkout', '-q', 'main'])
		&& put('${b}/unpushed.v', 'module x\n') && commit_all(b, 'unpushed')
		&& git(b, ['checkout', '-q', '--orphan', 'unrelated']) && commit_all(b, 'unrelated')
		&& git(b, ['checkout', '-q', '-b', 'feature', 'moved'])
		&& put('${b}/mine.v', 'module x\n') && commit_all(b, 'mine')
}

// base_cases checks that --base chooses the targets of a run that names none, and that a
// --base the run cannot use ends it.
fn (mut s Suite) base_cases(p string) {
	s.r = '${s.work}/runner-smoke-base'
	lp := ['--only', 'lenient_parse']
	with_base := fn [lp] (rev string) []string {
		mut args := lp.clone()
		args << ['--base', rev]
		return args
	}
	one := r'run_detectors: 1 target file\(s\), base '
	// The local main lacks merged.v, which --base moved already has.
	s.smoke('${p}/base-limits-the-targets-to-the-branch', 0, one, with_base('moved'))
	s.smoke('${p}/base-target-is-the-branch-file', 0, r'target: mine\.v', with_base('moved'))
	for bad in ['no_such_rev', ''] {
		name := if bad == '' { 'empty' } else { 'unknown' }
		msg := r'--base: unknown revision'
		s.smoke('${p}/${name}-base-ends-the-run', 2, msg, ['--base=${bad}'])
		s.smoke('${p}/${name}-base-with-files-ends-the-run', 2, msg, ['--base=${bad}', 'mine.v'])
	}
	// git's rev-parse takes ^HEAD, and no file can be read through it.
	s.smoke('${p}/excluded-base-with-files-ends-the-run', 2, r'--base: unknown revision', [
		'--base=^HEAD',
		'mine.v',
	])
	s.smoke('${p}/unrelated-base-ends-the-run', 2, 'no diff from unrelated to HEAD', with_base('unrelated'))
	said := run(s.r, [s.runner.cmd[0], '--only', 'lenient_parse', '--base', 'unrelated'],
		s.env_of(s.runner), s.limit)
	s.check_eq('${p}/failed-diff-adds-no-blank-line', said.out.ends_with('\n\n').str(), 'false')
	s.smoke('${p}/failed-diff-says-what-git-said', 2, 'no diff from unrelated to HEAD: fatal: .*merge base',
		with_base('unrelated'))
	s.smoke('${p}/unrelated-base-with-files-scans-them', 0, one, ['--only', 'lenient_parse', '--base',
		'unrelated', 'mine.v'])
	s.smoke('${p}/tree-base-ends-the-run-without-files', 2, r'no diff from moved\^\{tree\} to HEAD',
		with_base('moved^{tree}'))
	s.smoke('${p}/tree-base-with-files-scans-them', 0, one, ['--only', 'lenient_parse', '--base',
		'moved^{tree}', 'mine.v'])
	// merged.v and mine.v are both in the branch diff from `pushed`.
	s.smoke('${p}/base-takes-every-branch-file', 0, r'run_detectors: 2 target file\(s\), base ',
		with_base('pushed'))
	// On main with a commit that `pushed` has not.
	if !git(s.r, ['checkout', '-q', 'main']) {
		s.bad('runner-smoke/${p}/base-repo-main', 'could not check out main')
		return
	}
	s.smoke('${p}/base-sees-unpushed-commits-on-main', 0, r'target: unpushed\.v', with_base('pushed'))
	s.smoke('${p}/unpushed-commit-is-the-one-target', 0, one, with_base('pushed'))
	if !add('${s.r}/first.v', '// edited\n') {
		s.bad('runner-smoke/${p}/base-repo-edit', 'could not edit first.v')
		return
	}
	s.smoke('${p}/base-keeps-unpushed-beside-an-edit', 0, r'target: unpushed\.v', with_base('pushed'))
	s.smoke('${p}/base-takes-the-edit-too', 0, r'run_detectors: 2 target file\(s\), base ',
		with_base('pushed'))
	// With a file to scan, only the failed diff itself can end the run.
	s.smoke('${p}/unrelated-base-ends-the-run-beside-an-edit', 2, 'no diff from unrelated to HEAD',
		with_base('unrelated'))
}

// trace2_cases runs the runner under a global git config that makes git write to stderr on every
// call: none of that may reach a path, a file list or a file's content the runner reads from git.
// The first row of each target shows that git does write there.
fn (mut s Suite) trace2_cases(p string) {
	saved := s.runner
	s.r = '${s.work}/runner-smoke'
	for key in ['normalTarget', 'perfTarget', 'eventTarget'] {
		config := '${s.work}/trace2-${p}-${key}.gitconfig'
		if !put(config, '[trace2]\n\t${key} = 2\n') {
			s.bad('runner-smoke/${p}/${key}', 'could not write ${config}')
			continue
		}
		s.runner = s.with(saved, {
			'GIT_CONFIG_GLOBAL': config
		})
		asked := run(s.r, ['git', 'rev-parse', '--show-toplevel'], s.env_of(s.runner), s.limit)
		s.check_eq('${p}/${key}-makes-git-write-to-stderr', (asked.stderr != '').str(), 'true')
		s.smoke('${p}/${key}-named-file-is-scanned', 1, 'summary: 1 detector runs, 1 flagged', [
			'--only',
			'lenient_parse',
			'vlib/x/parse.v',
		])
		s.smoke('${p}/${key}-no-arg-selects-the-same-files', 1, noarg_count, [])
		// The line number is that of the doc in git: a trace line in the extracted copy moves it.
		s.smoke('${p}/${key}-extracted-file-holds-no-trace', 1, docs_line, [
			'--at',
			'feature',
			'doc/docs.md',
		])
	}
	s.runner = saved
}

// many_git_calls_case runs the runner over more changed files than it could read if each call
// of git left its pipes open: the file limit is 64 and there is one call or more per file.
fn (mut s Suite) many_git_calls_case(p string) {
	saved := s.runner
	d := '${s.work}/many-files'
	mut made := put('${d}/m/f0.v', '') && git(d, ['init', '-q', '-b', 'master'])
	for i in 0 .. 80 {
		made = made && put('${d}/m/f${i}.v', 'module m\n')
	}
	made = made && commit_all(d, 'one') && git(d, ['checkout', '-q', '-b', 'feature'])
	for i in 0 .. 80 {
		made = made && put('${d}/m/f${i}.v', 'module m\n\nfn f${i}() {}\n')
	}
	if !made || !commit_all(d, 'two') {
		s.bad('runner-smoke/${p}/many-git-calls', 'could not build ${d}')
		return
	}
	s.r = d
	mut cmd := ['sh', '-c', r'ulimit -n 64 && exec "$0" "$@"']
	cmd << saved.cmd
	s.runner = Runner{
		cmd: cmd
		env: saved.env
	}
	s.smoke('${p}/many-git-calls-end-well', 0, 'summary: 80 detector runs, 0 flagged', [
		'--only',
		'lenient_parse',
	])
	// A run that is out of file numbers ends the same way. A call of git that got no pipe writes
	// to the output of the runner itself, so a line of a file shows there.
	cmd << ['--only', 'lenient_parse']
	out := run(s.r, cmd, s.env_of(s.runner), s.limit).out
	s.check_eq('${p}/no-git-call-keeps-a-file-open', out.contains('module m').str(), 'false')
	s.runner = saved
}

// marked gives the lines of `out` that start with `mark`, each ended by `;`.
fn marked(out string, mark string) string {
	return lines_of(out).filter(it.starts_with(mark)).map(it + ';').join('')
}

// report_cases checks what the runner selects and prints where the rows above read one line of
// its output or one of several targets. Stand-ins are planted as two of the detectors.
fn (mut s Suite) report_cases(p string) {
	saved := s.runner
	defer {
		s.runner = saved
	}
	d := '${s.work}/report-${p}'
	cache := '${s.work}/xr-${p}'
	lp := '${root}/detectors/detect_lenient_parse.v'
	made := put('${d}/a.v', 'module x\n') && put('${d}/b.v', 'module x\n')
		&& put('${d}/d/x.v', 'module x\n') && put('${d}/d/y.v', 'module x\n')
		&& put('${d}/d/other.txt', 'text\n') && put('${d}/note.txt', 'text\n')
		&& git(d, ['init', '-q', '-b', 'main', '.']) && commit_all(d, 'one')
		&& git(d, ['checkout', '-q', '-b', 'feature'])
	if !made {
		s.bad('runner-smoke/${p}/report-repo', 'could not build ${d}')
		return
	}
	s.r = d
	s.runner = s.with(saved, {
		'XDG_CACHE_HOME': cache
	})
	bins := '${cache}/review-tools-bin'
	env := s.env_of(s.runner)
	mut plain := saved.cmd.clone()
	plain << ['--only', 'lenient_parse']
	s.plant(bins, 'detect_lenient_parse', lp, r"printf 'first\nsecond\n   \n\n'; exit 1")
	mut cmd := plain.clone()
	cmd << ['--base', 'main', 'a.v']
	mut out := run(d, cmd, env, s.limit).out
	s.check_eq('${p}/a-given-base-is-named-alone-in-the-header', marked(out, '=== run_detectors'),
		'=== run_detectors: 1 target file(s), base main ===;')
	s.check_eq('${p}/the-flag-line-ends-with-the-last-line-that-is-not-blank', lines_of(out).any(it.contains('[FLAG]')
		&& it.ends_with(' second')).str(), 'true')
	s.check_eq('${p}/flagged-output-is-listed-in-order', marked(out, '         |'),
		'         | first;         | second;         |    ;')
	s.check_eq('${p}/a-scanned-file-is-not-said-to-have-no-detector', out.contains('no detector applies').str(),
		'false')
	cmd = plain.clone()
	cmd << ['a.v', 'gone1.v', 'gone2.v']
	out = run(d, cmd, env, s.limit).out
	s.check_eq('${p}/skipped-files-are-listed-in-order', marked(out, '--- skipped'), '--- skipped: gone1.v (no such file);--- skipped: gone2.v (no such file);')
	cmd = plain.clone()
	cmd << ['gone1.v', 'gone2.v']
	out = run(d, cmd, env, s.limit).out
	s.check_eq('${p}/skipped-files-alone-are-each-said', marked(out, 'run_detectors: skipped'),
		'run_detectors: skipped: gone1.v (no such file);run_detectors: skipped: gone2.v (no such file);')
	// Of d/x.v the siblings come from the revision too, and only those that are V source.
	s.plant(bins, 'detect_lenient_parse', lp, r'ls "$(dirname "$1")"; exit 1')
	cmd = plain.clone()
	cmd << ['--at', 'main', 'd/x.v']
	out = run(d, cmd, env, s.limit).out
	s.check_eq('${p}/at-extracts-only-v-siblings', marked(out, '         |'),
		'         | x.v;         | y.v;')
	s.plant(bins, 'detect_lenient_parse', lp, 'exit 7')
	s.plant(bins, 'detect_info_leak', '${root}/detectors/detect_info_leak.v', 'exit 7')
	s.smoke('${p}/failed-detectors-are-each-named-once-in-order', 2, ', 2 ended in error: detect_info_leak, detect_lenient_parse ===',
		['--only', '_le', 'a.v', 'b.v'])
	s.plant(bins, 'detect_lenient_parse', lp, r'echo "base=$2"; exit 1')
	// A changed file that no detector takes is no target when none is named.
	if !add('${d}/a.v', '// edited\n') || !add('${d}/note.txt', 'edited\n') {
		s.bad('runner-smoke/${p}/report-repo-edit', 'could not edit ${d}')
		return
	}
	s.smoke('${p}/no-arg-leaves-out-a-changed-file-of-no-kind', 1, r'run_detectors: 1 target file\(s\), base ',
		['--only', 'lenient_parse'])
	// A git that fails every diff from the merge base, as a damaged repo would.
	wrap := '${s.work}/no-diff-${p}'
	real_git := os.find_abs_path_of_executable('git') or { 'git' }
	text := '#!/bin/sh\nfor a; do case "$a" in *...HEAD) exit 128;; esac; done\nexec "${real_git}" ' +
		r'"$@"' + '\n'
	if !put('${wrap}/git', text) {
		s.bad('runner-smoke/${p}/no-diff-git', 'could not write ${wrap}/git')
		return
	}
	os.chmod('${wrap}/git', 0o755) or { s.bad('runner-smoke/${p}/no-diff-git', 'could not chmod') }
	s.runner = s.with(saved, {
		'XDG_CACHE_HOME': cache
		'PATH':           '${wrap}:${os.getenv('PATH')}'
	})
	s.smoke('${p}/a-failed-branch-diff-with-no-base-given-ends-no-run', 1, '1 detector runs, 1 flagged',
		['--only', 'lenient_parse'])
	// A git that is a script with no `#!` line: a shell runs it, as os.exec does.
	if !put('${wrap}/git', 'exec "${real_git}" ' + r'"$@"' + '\n') {
		s.bad('runner-smoke/${p}/no-shebang-git', 'could not write ${wrap}/git')
		return
	}
	s.smoke('${p}/a-git-script-with-no-shebang-line-is-run', 1, '1 detector runs, 1 flagged',
		['--only', 'lenient_parse', 'a.v'])
	// A git that writes more to stderr than a pipe holds before it answers: the runner reads both
	// streams at once, or git waits to write and the runner waits to read.
	loud := '#!/bin/sh\nhead -c 262144 /dev/zero >&2\nexec "${real_git}" ' + r'"$@"' + '\n'
	if !put('${wrap}/git', loud) {
		s.bad('runner-smoke/${p}/loud-git', 'could not write ${wrap}/git')
		return
	}
	s.smoke('${p}/a-git-that-fills-the-stderr-pipe-is-read', 1, '1 detector runs, 1 flagged',
		['--only', 'lenient_parse', 'a.v'])
	// A branch with no history in common with main has no merge base, so no base.
	s.runner = s.with(saved, {
		'XDG_CACHE_HOME': cache
	})
	if !git(d, ['checkout', '-q', '--orphan', 'alone']) || !commit_all(d, 'alone') {
		s.bad('runner-smoke/${p}/report-repo-orphan', 'could not make the branch alone')
		return
	}
	cmd = plain.clone()
	cmd << 'a.v'
	out = run(d, cmd, env, s.limit).out
	s.check_eq('${p}/with-no-merge-base-the-header-names-none', marked(out, '=== run_detectors'),
		'=== run_detectors: 1 target file(s), base none ===;')
	s.check_eq('${p}/with-no-base-the-detector-gets-none', marked(out, '         |'), '         | base=;')
}

// fresh makes `dir` anew, with a doc folder in it.
fn fresh(dir string) bool {
	os.rmdir_all(dir) or {}
	os.mkdir_all('${dir}/doc') or { return false }
	return true
}

// arm_folder puts the two files of the arm-parity known_bad case into `dir`, and a file that
// sorts before them.
fn arm_folder(dir string) bool {
	arm := '${here}/detect_settings_arm_parity/known_bad/comment_only_arm'
	return copy_to('${arm}/h2_conn.v', '${dir}/h2_conn.v')
		&& copy_to('${arm}/h2_mux_conn.v', '${dir}/h2_mux_conn.v')
		&& put('${dir}/h2_a.v', 'module http\n')
}

// unreadable runs the plain runner with the compiler `vc`, which it must refuse to read.
fn (mut s Suite) unreadable(saved Runner, p string, vc string) {
	s.runner = s.with(saved, {
		'XDG_CACHE_HOME': '${s.work}/vk-${p}'
		'DETECT_V':       vc
	})
	s.smoke('${p}/unreadable-compiler-ends-the-run', 2, 'cannot read the V compiler ${vc}( |:|$)',
		['--only', 'lenient_parse', 'vlib/x/parse.v'])
}

// runner_cases runs every smoke check through the built runner.
fn (mut s Suite) runner_cases() {
	p := 'v'
	saved := s.runner
	w := s.work
	lp := '${root}/detectors/detect_lenient_parse.v'
	only_lp := ['--only', 'lenient_parse', 'vlib/x/parse.v']
	at_lp := ['--at', 'master', '--only', 'lenient_parse', 'vlib/x/parse.v']
	only_le := ['--only', '_le', 'vlib/x/parse.v']
	one_flagged := 'summary: 1 detector runs, 1 flagged'
	// The two repos with no master come first, while the runner is the plain one. Each is on
	// feature with nothing uncommitted, so the added line is found from the base alone.
	status := ['git', 'status', '--porcelain', '--branch']
	s.r = '${w}/runner-smoke-main'
	s.check_eq('${p}/the-main-repo-is-on-a-committed-feature', run(s.r, status, base_env(),
		s.limit).out, '## feature\n')
	s.smoke('${p}/no-master-falls-back-to-main', 1, docs_flag, [])
	s.smoke('${p}/no-master-header-names-main', 1, r'base [0-9a-f]+ \(merge base of main and HEAD\)',
		[])
	s.r = '${w}/runner-smoke-origin'
	s.check_eq('${p}/the-origin-repo-is-on-a-committed-feature', run(s.r, status, base_env(),
		s.limit).out, '## feature\n')
	s.smoke('${p}/no-master-or-main-falls-back-to-origin-head', 1, docs_flag, [])
	s.smoke('${p}/no-master-header-names-origin-head', 1, r'base [0-9a-f]+ \(merge base of origin/trunk and HEAD\)',
		[])
	s.base_cases(p)
	s.trace2_cases(p)
	s.many_git_calls_case(p)
	s.report_cases(p)
	s.r = '${w}/runner-smoke'
	s.smoke('${p}/no-arg-flags-changed-file', 1, flag_lp, [])
	s.smoke('${p}/at-master-passes', 0, '@ master', ['--at', 'master', 'vlib/x/parse.v'])
	s.smoke('${p}/at-equals-form', 0, '@ master', ['--at=master', 'vlib/x/parse.v'])
	// A path polluted with backslashes and a carriage return must be normalised.
	s.smoke('${p}/normalised-path', 1, r'target: vlib/x/parse\.v', ['vlib\\x\\parse.v\r'])
	s.smoke('${p}/docs-target-gets-base-copy', 1, docs_flag, ['doc/docs.md'])
	s.smoke('${p}/docs-target-lists-the-new-line', 1, docs_line, ['doc/docs.md'])
	s.smoke('${p}/no-arg-selects-changed-docs', 1, docs_flag, [])
	s.smoke('${p}/no-arg-selects-working-tree-docs', 1, wt_flag, [])
	s.smoke('${p}/no-arg-skips-other-kinds', 1, noarg_count, [])
	// A V script is V source: named or changed, the V detectors scan it.
	s.smoke('${p}/no-arg-selects-changed-vsh', 1, r'target: tools/parse\.vsh', [])
	s.smoke('${p}/vsh-target-is-scanned', 1, one_flagged, ['--only', 'lenient_parse', 'tools/parse.vsh'])
	// Every detector not tied to a file name takes a script, as it takes a .v source.
	s.smoke('${p}/vsh-target-gets-every-general-detector', 1, 'summary: 15 detector runs, ',
		['tools/parse.vsh'])
	s.smoke('${p}/at-master-scans-old-docs', 0, docs_at_ok, ['--at', 'master', 'doc/docs.md'])
	s.smoke('${p}/at-master-scans-every-target', 0, r'2 target file\(s\) @ master', [
		'--at',
		'master',
		'doc/docs.md',
		'vlib/x/parse.v',
	])
	s.smoke('${p}/at-master-extracts-target-siblings', 1, 'summary: 2 detector runs, 2 flagged',
		['--at', 'master', '--only', 'settings_arm_parity', 'vlib/h2a/h2_mux_conn.v',
			'vlib/h2b/h2_mux_conn.v'])
	s.smoke('${p}/base-option-sets-the-base-copy', 0, docs_at_ok, ['--base', 'feature', 'doc/docs.md'])
	s.smoke('${p}/base-equals-form', 0, docs_at_ok, ['--base=feature', 'doc/docs.md'])
	s.smoke('${p}/only-option-picks-detectors', 1, one_flagged, only_lp)
	s.smoke('${p}/only-equals-form', 1, one_flagged, ['--only=lenient_parse', 'vlib/x/parse.v'])
	s.smoke('${p}/missing-named-target-is-reported', 1, r'skipped: doc/missing\.md', [
		'doc/missing.md',
		'doc/docs.md',
	])
	s.smoke('${p}/target-no-detector-takes-is-reported', 1, 'no detector applies to this file',
		['notes.txt', 'doc/docs.md'])
	// The needed detectors are those of every target, not of the last one only.
	s.smoke('${p}/first-target-decides-what-is-needed-too', 1, '${one_flagged} ===', [
		'--only',
		'settings_arm_parity',
		'vlib/h2a/h2_mux_conn.v',
		'doc/docs.md',
	])
	// A cold cache builds only what the run needs, with the compiler find_v picks.
	s.runner = s.with(saved, {
		'XDG_CACHE_HOME': '${w}/cold-${p}'
	})
	s.smoke('${p}/cold-cache-builds-the-needed-detector', 1, one_flagged, only_lp)
	mut n := count_of('${w}/cold-${p}/review-tools-bin', 'detect_')
	if n == 1 {
		s.pass++
	} else {
		s.bad('runner-smoke/${p}/cold-cache-holds-one-detector', '${n} detector builds, expected 1')
	}
	// Builds already in the shared temp folder are never run: the cache lived there
	// before rev 122, under names anyone could predict from the sources.
	s.plant('${w}/tmp-${p}/review-tools-bin', 'detect_lenient_parse', lp, 'echo PLANTED; exit 7')
	s.runner = s.with(saved, {
		'TMPDIR':         '${w}/tmp-${p}'
		'XDG_CACHE_HOME': '${w}/cache-${p}'
	})
	s.smoke('${p}/shared-temp-builds-are-not-run', 1, flag_lp, only_lp)
	// The per-run folder is new and private: a build in the user's own cache reports it.
	s.plant('${w}/cache-${p}/review-tools-bin', 'detect_lenient_parse', lp, r'echo "TMPDIR_SEEN $(ls -ld .. | cut -c1-10) $(basename "$(cd .. && pwd)")"')
	s.smoke('${p}/per-run-folder-is-private', 0, 'TMPDIR_SEEN drwx------ run_detectors_[0-9]+_[0-9a-f]{16}',
		at_lp)
	// Every run removes its per-run folder, whatever its exit: V's exit() runs no
	// defer, and before rev 122 each flagged or failed run left its folder behind.
	os.mkdir_all('${w}/leak-${p}') or {}
	s.runner = s.with(saved, {
		'TMPDIR': '${w}/leak-${p}'
	})
	s.smoke('${p}/leak-flagged', 1, flag_lp, only_lp)
	s.smoke('${p}/leak-clean', 0, '@ master', at_lp)
	s.smoke('${p}/leak-no-target', 2, 'no target', ['doc/missing.md'])
	s.smoke('${p}/leak-unknown-revision', 2, 'unknown revision', ['--at', 'no-such-rev',
		'vlib/x/parse.v'])
	s.smoke('${p}/leak-nothing-checked', 2, 'nothing was checked', ['notes.txt'])
	n = count_of('${w}/leak-${p}', 'run_detectors_')
	if n == 0 {
		s.pass++
	} else {
		s.bad('runner-smoke/${p}/per-run-folders-are-removed', '${n} left in the temp dir')
	}
	// A relative temp folder: under --at the runner works inside its per-run folder, where
	// a relative path to the base copies leads nowhere (rev 129).
	os.mkdir_all('${s.r}/reltmp-${p}') or {}
	s.runner = s.with(saved, {
		'TMPDIR': 'reltmp-${p}'
	})
	s.smoke('${p}/relative-temp-keeps-base-copies', 1, docs_flag, ['--at', 'feature', '--base',
		'master', 'doc/docs.md'])
	os.rmdir_all('${s.r}/reltmp-${p}') or {}
	// A temp folder spelled with `..` after a link: the per-run folder goes where the system
	// reads that path, in the parent of the link's target (rev 129).
	os.mkdir_all('${w}/dd-${p}/real/inside') or {}
	os.mkdir_all('${w}/dd-${p}/top') or {}
	os.rm('${w}/dd-${p}/top/lnk') or {}
	os.symlink('${w}/dd-${p}/real/inside', '${w}/dd-${p}/top/lnk') or {
		s.bad('runner-smoke', 'could not make the link ${w}/dd-${p}/top/lnk')
	}
	s.plant('${w}/cache-${p}/review-tools-bin', 'detect_lenient_parse', lp, r'echo "TMPREAL $(cd .. && pwd -P)"')
	cache := '${w}/cache-${p}'
	s.runner = s.with(saved, {
		'TMPDIR':         '${w}/dd-${p}/top/lnk/..'
		'XDG_CACHE_HOME': cache
	})
	s.smoke('${p}/dotdot-temp-is-read-as-the-system-reads-it', 0, 'TMPREAL ${os.real_path(w)}/dd-${p}/real/run_detectors_',
		at_lp)
	// A relative temp folder is the one below the folder the runner is started from, not
	// below the repo root it moves to: one that is only in `sub` is used, one only at the
	// root is not.
	os.mkdir_all('${s.r}/sub/insub-${p}') or {}
	os.mkdir_all('${s.r}/atroot-${p}') or {}
	real_r := os.real_path(s.r)
	s.runner = Runner{
		cmd: saved.cmd
		env: {
			'TMPDIR':         'insub-${p}'
			'XDG_CACHE_HOME': cache
		}
		sub: 'sub'
	}
	s.smoke('${p}/relative-temp-is-below-the-start-folder', 0, 'TMPREAL ${real_r}/sub/insub-${p}/run_detectors_',
		at_lp)
	s.runner = Runner{
		cmd: saved.cmd
		env: {
			'TMPDIR':         'atroot-${p}'
			'XDG_CACHE_HOME': cache
		}
		sub: 'sub'
	}
	s.smoke('${p}/relative-temp-is-not-below-the-repo-root', 2, 'cannot create a private folder .*/sub/atroot-',
		at_lp)
	// The same with `..` after a link: the link's target decides, not the text of the path.
	os.mkdir_all('${s.r}/sub/reldd-${p}/real/inside') or {}
	os.mkdir_all('${s.r}/sub/reldd-${p}/top') or {}
	os.symlink('../real/inside', '${s.r}/sub/reldd-${p}/top/lnk') or {
		s.bad('runner-smoke', 'could not make the link ${s.r}/sub/reldd-${p}/top/lnk')
	}
	s.runner = Runner{
		cmd: saved.cmd
		env: {
			'TMPDIR':         'reldd-${p}/top/lnk/..'
			'XDG_CACHE_HOME': cache
		}
		sub: 'sub'
	}
	s.smoke('${p}/relative-dotdot-temp-follows-the-link', 0, 'TMPREAL ${real_r}/sub/reldd-${p}/real/run_detectors_',
		at_lp)
	os.rmdir_all('${s.r}/sub') or {}
	os.rmdir_all('${s.r}/atroot-${p}') or {}
	// An empty TMPDIR is the system's temp folder, /tmp, as before: on macOS the runner reads
	// TMPDIR itself, and an empty one must not become the folder it starts in.
	s.runner = s.with(saved, {
		'TMPDIR':         ''
		'XDG_CACHE_HOME': cache
	})
	s.smoke('${p}/empty-temp-is-the-system-temp', 0, 'TMPREAL ${os.real_path('/tmp')}/run_detectors_',
		at_lp)
	// The compiler is part of a detector's build key (rev 131): a build is reused only with
	// the same compiler, whatever path it is named by. Each wrapper logs its own tag and what
	// it built.
	vw := '${w}/vw-${p}'
	vl := '${w}/vlog-${p}'
	os.rm(vl) or {}
	s.mkwrap('${vw}/one', 'one', vl)
	s.mkwrap('${vw}/two', 'two', vl)
	os.rm('${vw}/link') or {}
	os.symlink('${vw}/one', '${vw}/link') or {
		s.bad('runner-smoke', 'could not make the link ${vw}/link')
	}
	// The order tells the builds apart: `two` builds, `one` builds, and neither the second
	// `one`, the second `two` nor the link to `one` builds again.
	for vc in ['two', 'one', 'one', 'two', 'link'] {
		s.runner = s.with(saved, {
			'XDG_CACHE_HOME': '${w}/vk-${p}'
			'DETECT_V':       '${vw}/${vc}'
		})
		s.smoke('${p}/runs-with-compiler-${vc}', 1, flag_lp, only_lp)
	}
	s.check_eq('${p}/another-compiler-rebuilds-and-the-same-one-does-not', log_of(vl),
		'two detect_lenient_parse;one detect_lenient_parse;')
	// A compiler that cannot be read ends the run, builds in the cache or not.
	// Not a FIFO either, or any other special file: reading one would hang the run.
	if run(w, ['mkfifo', '${vw}/fifo'], base_env(), s.limit).rc != 0 {
		s.bad('runner-smoke', 'could not make the FIFO ${vw}/fifo')
	}
	s.unreadable(saved, p, '/no/such/v')
	s.unreadable(saved, p, 'no_such_v_name')
	s.unreadable(saved, p, vw)
	s.unreadable(saved, p, '${vw}/fifo')
	// Root reads a file without read permission, so that one is no case for root.
	s.mkwrap('${vw}/noread', 'noread', vl)
	os.chmod('${vw}/noread', 0o111) or { s.bad('runner-smoke', 'could not chmod ${vw}/noread') }
	if os.getuid() != 0 {
		s.unreadable(saved, p, '${vw}/noread')
	}
	// Which compiler: DETECT_V (a bare name is looked up on PATH), else `v` on PATH, else the
	// target repo's own. The wrapper in the target repo must not be used before the one on
	// PATH.
	path := os.getenv('PATH')
	os.rm(vl) or {}
	s.mkwrap('${vw}/named/vnamed', 'named', vl)
	s.mkwrap('${vw}/path/v', 'path', vl)
	s.mkwrap('${s.r}/v', 'repo', vl)
	s.runner = s.with(saved, {
		'PATH':           '${vw}/named:${path}'
		'XDG_CACHE_HOME': '${w}/vn-${p}'
		'DETECT_V':       'vnamed'
	})
	s.smoke('${p}/a-bare-compiler-name-is-looked-up-on-path', 1, flag_lp, only_lp)
	s.check_eq('${p}/the-named-compiler-built', log_of(vl), 'named detect_lenient_parse;')
	// A DETECT_V with a separator is a path from the folder the run starts in, here two
	// below the repo root: from the cache folder, where the builds run, it leads nowhere.
	os.rm(vl) or {}
	s.runner = Runner{
		cmd: saved.cmd
		env: {
			'XDG_CACHE_HOME': '${w}/vs-${p}'
			'DETECT_V':       '../../../vw-${p}/one'
		}
		sub: 'vlib/x'
	}
	s.smoke('${p}/a-relative-compiler-path-is-from-the-start-folder', 1, flag_lp, only_lp)
	s.check_eq('${p}/the-relative-compiler-built', log_of(vl), 'one detect_lenient_parse;')
	os.rm(vl) or {}
	s.runner = s.with(saved, {
		'PATH':           '${vw}/path:${path}'
		'XDG_CACHE_HOME': '${w}/vd-${p}'
	})
	s.smoke('${p}/with-detect-v-and-another-v-on-path', 1, flag_lp, only_lp)
	s.check_eq('${p}/the-compiler-on-path-did-not-build', log_of(vl), '')
	s.runner = Runner{
		cmd:  saved.cmd
		env:  {
			'PATH':           '${vw}/path:${path}'
			'XDG_CACHE_HOME': '${w}/vp-${p}'
		}
		bare: true
	}
	s.smoke('${p}/with-v-on-path-and-in-the-repo', 1, flag_lp, only_lp)
	s.check_eq('${p}/the-compiler-on-path-built', log_of(vl), 'path detect_lenient_parse;')
	os.rm(vl) or {}
	// Two folders hold one name: the PATH without `v` must keep the earlier one's.
	if !put('${vw}/first/fixture-order', 'first') || !put('${vw}/second/fixture-order', 'second') {
		s.bad('runner-smoke', 'could not write the two fixture-order files')
	}
	no_v := s.path_without('v', '${vw}/first:${vw}/second:${path}')
	s.check_eq('${p}/the-path-without-v-keeps-the-earlier-folder', os.read_file('${no_v}/fixture-order') or {
		''
	}, 'first')
	s.runner = Runner{
		cmd:  saved.cmd
		env:  {
			'PATH':           no_v
			'XDG_CACHE_HOME': '${w}/vr-${p}'
		}
		bare: true
	}
	s.smoke('${p}/with-v-in-the-repo-only', 1, flag_lp, only_lp)
	s.check_eq('${p}/the-repos-own-compiler-built', log_of(vl), 'repo detect_lenient_parse;')
	os.rm('${s.r}/v') or {}
	os.mkdir('${s.r}/v') or {}
	s.smoke('${p}/a-folder-named-v-is-no-compiler', 2, 'no V compiler found', only_lp)
	os.rmdir('${s.r}/v') or {}
	if !put('${s.r}/v', '') {
		s.bad('runner-smoke', 'could not write ${s.r}/v')
	}
	os.chmod('${s.r}/v', 0o644) or {}
	s.smoke('${p}/a-file-that-cannot-run-is-no-compiler', 2, 'no V compiler found', only_lp)
	os.rm('${s.r}/v') or {}
	s.smoke('${p}/no-compiler-at-all', 2, 'no V compiler found', only_lp)
	// A detector that does not build is named and the run exits 2; before rev 131 it was
	// left out and the run could exit 0. In this copy one detector does not compile, one is
	// gone.
	br := '${w}/rt-broken'
	os.mkdir_all(br) or {}
	os.cp_all('${root}/detectors', '${br}/detectors', true) or {
		s.bad('runner-smoke', 'could not copy the detectors to ${br}')
	}
	put('${br}/detectors/detect_info_leak.v', 'module main\n\nfn main() {\n\tno_such_function()\n}\n')
	os.rm('${br}/detectors/detect_unsafe_blocks.v') or {}
	rd_broken := s.bin_of('rd-broken')
	s.build('${br}/detectors/run_detectors.v', rd_broken)
	broken := Runner{
		cmd: [rd_broken]
		env: {
			'XDG_CACHE_HOME': '${w}/xb'
		}
	}
	s.runner = broken
	s.smoke('${p}/unbuilt-detector-is-named', 2, '${one_flagged}, 1 not built: detect_info_leak ===',
		only_le)
	s.smoke('${p}/unbuilt-detector-leaves-the-others-running', 2, flag_lp, only_le)
	s.smoke('${p}/unbuilt-detector-is-not-a-pass', 2, 'summary: 1 detector runs, 0 flagged, 1 not built: detect_info_leak ===',
		['--at', 'master', '--only', '_le', 'vlib/x/parse.v'])
	s.smoke('${p}/missing-detector-source-is-named', 2, 'summary: 0 detector runs, 0 flagged, 1 not built: detect_unsafe_blocks ===',
		['--only', 'unsafe_blocks', 'vlib/x/parse.v'])
	s.smoke('${p}/every-unbuilt-detector-is-named', 2, ', 2 not built: detect_info_leak, detect_unsafe_blocks ===',
		['vlib/x/parse.v'])
	// Only a detector the run needs counts: neither of the two applies to a .md target,
	// which two others take.
	s.smoke('${p}/unbuilt-detector-that-no-target-needs-does-not-count', 1, 'summary: 2 detector runs, 1 flagged ===',
		['doc/docs.md'])
	// An unbuilt detector did match: the run must not say that none did.
	unmatched := run(s.r, [rd_broken, '--only', 'info_leak', 'vlib/x/parse.v'], s.env_of(broken),
		s.limit)
	s.check_eq('${p}/unbuilt-is-not-reported-as-unmatched', lines_of(unmatched.out).filter(it.contains('no detector matched')).len.str(),
		'0')
	// A detector that ends in any other way than exit 0 or 1 gave no verdict: it is named,
	// once however many targets it failed on, and the run exits 2 (rev 131; it could exit 0
	// before).
	s.plant('${w}/xe-${p}/review-tools-bin', 'detect_lenient_parse', lp, 'echo CRASHED; exit 7')
	s.runner = Runner{
		cmd: [rd_broken]
		env: {
			'XDG_CACHE_HOME': '${w}/xe-${p}'
		}
	}
	s.smoke('${p}/unbuilt-and-failed-detectors-are-both-named', 2, ', 1 not built: detect_info_leak, 1 ended in error: detect_lenient_parse ===',
		only_le)
	s.runner = s.with(saved, {
		'XDG_CACHE_HOME': '${w}/xe-${p}'
	})
	s.smoke('${p}/failed-detector-is-not-a-pass', 2, 'summary: 1 detector runs, 0 flagged, 1 ended in error: detect_lenient_parse ===',
		only_lp)
	s.smoke('${p}/failed-detector-is-named-once', 2, 'summary: 2 detector runs, 0 flagged, 1 ended in error: detect_lenient_parse ===',
		['--only', 'lenient_parse', 'vlib/x/parse.v', 'vlib/h2a/h2_a.v'])
	s.plant('${w}/xe-${p}/review-tools-bin', 'detect_lenient_parse', lp, r'kill -9 $$')
	s.smoke('${p}/killed-detector-is-not-a-pass', 2, '1 ended in error: detect_lenient_parse ===',
		only_lp)
	// The one that fails runs first (the order is by name), so the other one's row comes
	// after it.
	s.plant('${w}/xf-${p}/review-tools-bin', 'detect_info_leak', '${root}/detectors/detect_info_leak.v',
		'echo CRASHED; exit 7')
	s.runner = s.with(saved, {
		'XDG_CACHE_HOME': '${w}/xf-${p}'
	})
	s.smoke('${p}/failed-detector-leaves-the-others-running', 2, flag_lp, only_le)
	s.limit_cases(saved, lp, only_lp, only_le)
}

// limit_cases checks --limit: a detector still running at the limit is ended and named, the
// others run, and neither its process nor a program that holds its output open keeps the run
// waiting. It also checks what a detector that cannot be started gives.
fn (mut s Suite) limit_cases(saved Runner, lp string, only_lp []string, only_le []string) {
	p := 'v'
	w := s.work
	late_lp := '1 ended at the 1 s limit: detect_lenient_parse on vlib/x/parse.v ==='
	s.runner = s.with(saved, {
		'XDG_CACHE_HOME': '${w}/xl-${p}'
	})
	bins := '${w}/xl-${p}/review-tools-bin'
	// The script becomes the `sleep`, so the process id it wrote is the one to look for.
	s.plant(bins, 'detect_lenient_parse', lp, 'echo $$ > "${w}/late-pid"\nexec sleep 300')
	mut one := ['--limit', '1']
	one << only_lp
	s.smoke('${p}/late-detector-is-named-and-is-no-pass', 2, 'summary: 1 detector runs, 0 flagged, ${late_lp}',
		one)
	pid := (os.read_file('${w}/late-pid') or { '' }).trim_space()
	s.check_eq('${p}/late-detector-wrote-its-id', (pid.int() > 1).str(), 'true')
	s.check_eq('${p}/late-detector-is-ended', run(w, ['ps', '-p', pid], base_env(), s.limit).rc.str(),
		'1')
	mut eq := ['--limit=1']
	eq << only_lp
	s.smoke('${p}/limit-equals-form', 2, late_lp, eq)
	// Each target it was late on is named.
	s.smoke('${p}/late-on-two-targets-names-both', 2, ', 2 ended at the 1 s limit: detect_lenient_parse on vlib/x/parse.v, detect_lenient_parse on vlib/h2a/h2_a.v ===',
		['--limit', '1', '--only', 'lenient_parse', 'vlib/x/parse.v', 'vlib/h2a/h2_a.v'])
	// The late one runs first (the order is by name), so the other one's row comes after it.
	s.plant('${w}/xm-${p}/review-tools-bin', 'detect_info_leak', '${root}/detectors/detect_info_leak.v',
		'exec sleep 300')
	s.runner = s.with(saved, {
		'XDG_CACHE_HOME': '${w}/xm-${p}'
	})
	mut others := ['--limit', '1']
	others << only_le
	s.smoke('${p}/late-detector-leaves-the-others-running', 2, flag_lp, others)
	// The shell's `sleep` keeps the output open after the shell is ended.
	s.runner = s.with(saved, {
		'XDG_CACHE_HOME': '${w}/xl-${p}'
	})
	s.plant(bins, 'detect_lenient_parse', lp, 'sleep 30\necho never')
	watch := time.new_stopwatch()
	s.smoke('${p}/late-detector-with-a-running-child', 2, late_lp, one)
	s.check_eq('${p}/the-child-is-not-waited-for', (watch.elapsed() < 15 * time.second).str(),
		'true')
	// Without --limit a detector has more than a moment.
	s.plant(bins, 'detect_lenient_parse', lp, 'sleep 3\nexit 1')
	s.smoke('${p}/no-limit-given-leaves-time', 1, 'summary: 1 detector runs, 1 flagged ===',
		only_lp)
	// One that closes its output and runs on is late too.
	s.plant(bins, 'detect_lenient_parse', lp, 'exec sleep 30 >&- 2>&-')
	closed := time.new_stopwatch()
	s.smoke('${p}/late-detector-that-closed-its-output', 2, late_lp, one)
	s.check_eq('${p}/the-closed-one-is-not-waited-for', (closed.elapsed() < 15 * time.second).str(),
		'true')
	// One that cannot be started gave no verdict: exit 1 would say that it flagged.
	for name in os.ls(bins) or { []string{} } {
		put('${bins}/${name}', 'no program\n')
	}
	s.smoke('${p}/detector-that-cannot-start-is-no-flag', 2, 'summary: 1 detector runs, 0 flagged, 1 ended in error: detect_lenient_parse ===',
		one)
	// The section detector copied the rest of a paragraph at each of its bytes: minutes for one
	// of this length, such as a long table.
	long := '${s.r}/doc/long.md'
	put(long, 'word '.repeat(130_000) + 'end. See RFC 9000 section 4.2.\n')
	s.runner = saved
	s.smoke('${p}/a-long-paragraph-is-read-in-time', 1, r'line 1: RFC 9000 §4\.2 \| See RFC', [
		'--limit',
		'20',
		'--only',
		'cited_sections',
		'doc/long.md',
	])
	// It also went through every section of a paragraph again for each of its sentences.
	put(long, 'The server sends it, see section 4.2 of RFC 9000.\n'.repeat(9000))
	s.smoke('${p}/many-sections-in-one-paragraph-are-read-in-time', 1, r'RESULT: 9000 citation', [
		'--limit',
		'20',
		'--only',
		'cited_sections',
		'doc/long.md',
	])
	os.rm(long) or {}
	// The runner does not start the sibling-arms detector, which takes a pattern: it went back to
	// the top of the file from each line that holds the pattern.
	arms := s.bin_of('detect_sibling_arms')
	s.check_eq('${p}/sibling-arms-is-built', s.build('${root}/detectors/detect_sibling_arms.v', arms).rc.str(),
		'0')
	hits := '${w}/hits.v'
	put(hits, 'module x\n\n' + 'fn f(a int) int {\n\treturn a\n}\n\n'.repeat(12_000))
	s.check_eq('${p}/sibling-arms-reads-many-hits-in-time', run(w, [arms, hits, 'a'], base_env(),
		20 * time.second).rc.str(), '0')
	s.runner = s.with(saved, {
		'XDG_CACHE_HOME': '${w}/xl-${p}'
	})
	// One that ends in time keeps its exit code and its stderr.
	s.plant(bins, 'detect_lenient_parse', lp, 'echo to-stdout\necho to-stderr >&2\nexit 1')
	s.smoke('${p}/stderr-is-part-of-the-output', 1, r'\| to-stderr', one)
	for bad in ['0', '-1', '5x', '86401', '99999999999999999999', ''] {
		s.smoke('${p}/limit-refuses-"${bad}"', 2, '--limit needs a number of seconds', [
			'--limit',
			bad,
			'vlib/x/parse.v',
		])
	}
	s.smoke('${p}/limit-without-a-value', 2, '--limit needs a number of seconds', [
		'vlib/x/parse.v',
		'--limit',
	])
	mut most := ['--limit', '86400']
	most << only_lp
	s.smoke('${p}/limit-takes-a-day', 1, 'summary: 1 detector runs, 1 flagged ===', most)
}

// all_rows fails the run when the checks of a platform, started at the totals `passed` and
// `failed`, added no failure and yet not `wanted` passed rows. After a failure the run exits 1
// anyway, and the checks may rightly have stopped.
fn (mut s Suite) all_rows(passed int, failed int, wanted int) {
	got := s.pass - passed
	if s.fail == failed && got != wanted {
		s.bad('runner-smoke/rows', '${got} rows passed, expected ${wanted}')
	}
}

// smoke_checks builds the repos and the runner and runs the smoke checks. With no compiler,
// or a runner that does not compile, they fail: a skip would let the suite pass having run
// none of them.
fn (mut s Suite) smoke_checks() {
	if !s.smoke_repos() {
		s.bad('runner-smoke', 'could not build repo')
		return
	}
	if s.vexe == '' {
		s.bad('runner-smoke/v', 'no V compiler (set DETECT_V or put v on PATH)')
		return
	}
	bin := s.bin_of('run_detectors')
	if s.build('${root}/detectors/run_detectors.v', bin).rc != 0 {
		s.bad('runner-smoke/v', 'detectors/run_detectors.v did not compile')
		return
	}
	s.runner = Runner{
		cmd: [bin]
	}
	s.runner_cases()
}

// windows_detector stands in for a detector in windows_cases: by DET_MODE it starts DET_CHILD and
// runs on, runs on alone, or prints its arguments and flags.
const windows_detector = r"import os
import time

fn main() {
	mode := os.getenv('DET_MODE')
	if mode == 'late' {
		os.setenv('DET_MODE', 'alone', true)
		mut p := os.new_process(os.getenv('DET_CHILD'))
		p.run()
	}
	if mode != '' {
		time.sleep(300 * time.second)
	}
	println('args ${os.args[1..]}')
	eprintln('to-stderr')
	exit(1)
}
"

// crashing_git ends every call with a negative exit code, but answers --version unless
// CRASH_VERSION is set.
const crashing_git = r"import os

fn main() {
	if os.args.len > 1 && os.args[1] == '--version' && os.getenv('CRASH_VERSION') == '' {
		exit(0)
	}
	exit(-1)
}
"

// windows_cases checks how the runner starts and ends a detector on Windows, where it goes
// through a second copy of itself and a job object, and how it runs git there.
fn (mut s Suite) windows_cases() {
	bin := s.bin_of('run_detectors')
	src := '${s.work}/stand_in.v'
	stand_in := s.bin_of('stand_in')
	child := s.bin_of('stand_in_child')
	s.r = '${s.work}/windows'
	if !put(src, windows_detector) || !put('${s.r}/a.v', 'module x\n') || !git(s.r, [
		'init',
		'-q',
	])
		|| s.build('${root}/detectors/run_detectors.v', bin).rc != 0
		|| s.build(src, stand_in).rc != 0 || !copy_to(stand_in, child) {
		s.bad('runner-smoke/windows', 'could not build the repo, the runner or the stand-in')
		return
	}
	stem := s.cached_build('${s.work}/xw/review-tools-bin', 'detect_lenient_parse', '${root}/detectors/detect_lenient_parse.v') or {
		''
	}
	planted := stem + '.exe'
	if !copy_to(stand_in, planted) {
		s.bad('runner-smoke/windows', 'could not plant ${planted}')
		return
	}
	args := ['--limit', '2', '--only', 'lenient_parse', 'a.v']
	env := {
		'XDG_CACHE_HOME': '${s.work}/xw'
		'DET_CHILD':      child
	}
	s.runner = Runner{
		cmd: [bin]
		env: env
	}
	// Alone, the word that makes the runner start a program is an option it does not know.
	s.smoke('windows/start-one-alone-is-an-unknown-option', 2, 'unknown option --start-one', [
		'--start-one',
	])
	s.smoke('windows/arguments-and-exit-code-arrive', 1, r"\| args \['a\.v', ''\]", args)
	s.smoke('windows/stderr-is-part-of-the-output', 1, r'\| to-stderr', args)
	// A global git config under which git writes to stderr on every call.
	traced := '${s.work}/trace2-windows.gitconfig'
	if put(traced, '[trace2]\n\tnormalTarget = 2\n') {
		mut traced_env := env.clone()
		traced_env['GIT_CONFIG_GLOBAL'] = traced
		s.runner = Runner{
			cmd: [bin]
			env: traced_env
		}
		s.smoke('windows/trace2-config-leaves-the-repo-root', 1, r"\| args \['a\.v', ''\]",
			args)
		s.runner = Runner{
			cmd: [bin]
			env: env
		}
	} else {
		s.bad('runner-smoke/windows/trace2', 'could not write ${traced}')
	}
	// A git.exe that starts and then fails with a negative code, as a program that crashes does.
	crash_src := '${s.work}/crashing_git.v'
	crash := '${s.work}/crashing-git/git.exe'
	if put(crash_src, crashing_git) && put('${s.work}/crashing-git/note', '')
		&& s.build(crash_src, crash).rc == 0 {
		mut crash_env := base_env()
		for k, v in env {
			crash_env[k] = v
		}
		drop(mut crash_env, 'PATH', true)
		crash_env['PATH'] = '${s.work}/crashing-git;${os.getenv('PATH')}'
		s.runner = Runner{
			cmd: [bin]
			env: crash_env
		}
		s.smoke('windows/negative-exit-code-of-git-is-a-failure', 2, 'run_detectors: not inside a git repository',
			args)
		crash_env['CRASH_VERSION'] = '1'
		s.runner = Runner{
			cmd: [bin]
			env: crash_env.clone()
		}
		s.smoke('windows/git-that-ends-negative-on-its-version-cannot-be-run', 2, 'run_detectors: git cannot be run: ',
			args)
	} else {
		s.bad('runner-smoke/windows/crashing-git', 'could not build ${crash}')
	}
	// A git.exe that is no program, first on PATH: exit 1 would read as a flagged run.
	junk := '${s.work}/junk-git'
	if put('${junk}/git.exe', 'no program') {
		mut junk_env := base_env()
		for k, v in env {
			junk_env[k] = v
		}
		drop(mut junk_env, 'PATH', true)
		junk_env['PATH'] = '${junk};${os.getenv('PATH')}'
		s.runner = Runner{
			cmd: [bin]
			env: junk_env
		}
		s.smoke('windows/git-that-cannot-start-is-no-flag', 2, 'run_detectors: git cannot be run: ',
			args)
	} else {
		s.bad('runner-smoke/windows/junk-git', 'could not write ${junk}/git.exe')
	}
	mut late := env.clone()
	late['DET_MODE'] = 'late'
	s.runner = Runner{
		cmd: [bin]
		env: late
	}
	s.smoke('windows/late-detector-is-named', 2, 'summary: 1 detector runs, 0 flagged, 1 ended at the 2 s limit: detect_lenient_parse on a.v ===',
		args)
	// Windows removes no program file that still runs.
	s.check_eq('windows/late-detector-is-ended', removed(planted).str(), 'true')
	s.check_eq('windows/the-program-it-started-is-ended', removed(child).str(), 'true')
	put(planted, 'no program')
	s.runner = Runner{
		cmd: [bin]
		env: env
	}
	s.smoke('windows/detector-that-cannot-start-is-no-flag', 2, 'summary: 1 detector runs, 0 flagged, 1 ended in error: detect_lenient_parse ===',
		args)
}

// removed removes the file `path` and reports whether that worked within 5 seconds.
fn removed(path string) bool {
	for _ in 0 .. 50 {
		os.rm(path) or {
			time.sleep(100 * time.millisecond)
			continue
		}
		return true
	}
	return false
}

// new_suite reads the settings from the environment and makes the scratch folder.
fn new_suite() Suite {
	mut s := Suite{
		verbose: os.getenv('VERBOSE') != ''
	}
	s.limit_s = os.getenv('FIXTURE_TIMEOUT').int()
	if s.limit_s <= 0 {
		s.limit_s = 60
	}
	s.limit = s.limit_s * time.second
	s.work = os.getenv('FIXTURE_WORK')
	if s.work == '' {
		s.work = os.join_path(os.temp_dir(), 'fixtures.${os.getpid()}_${time.now().unix_micro()}')
		os.mkdir(s.work, mode: 0o700) or {
			eprintln('run_fixtures: cannot make the scratch folder ${s.work}: ${err}')
			exit(2)
		}
	}
	os.mkdir_all('${s.work}/bin') or {
		eprintln('run_fixtures: cannot make the scratch folder ${s.work}/bin: ${err}')
		exit(2)
	}
	// The compiler for the detectors: $DETECT_V, else `v` on PATH, as a full path. A DETECT_V
	// that names no program is kept as given, and every build with it then fails. The
	// compiler's id is its content, as the runner puts it in a build's key.
	// V's lookup takes a path only with the system's separator.
	named := os.getenv('DETECT_V')
	s.vexe = os.find_abs_path_of_executable(if named == '' {
		'v'
	} else {
		named.replace('/', os.path_separator)
	}) or { named }
	s.vid = sha256.sum(os.read_bytes(s.vexe) or { []u8{} }).hex()
	return s
}

// main_run runs the suite for the detectors named in `names`, or for all of them and the
// other checks when none is named, and returns the exit code.
fn main_run(names []string) int {
	mut s := new_suite()
	all := names.len == 0
	mut dets := names.map(it.trim_right('/'))
	if all {
		dets = (os.ls(here) or { []string{} }).filter(it.starts_with('detect_')
			&& os.is_dir('${here}/${it}'))
		dets.sort()
		// FIXTURE_SMOKE_ONLY=1 skips the per-detector cases and runs the rest (the runner
		// smoke checks above all), for a mutation run over run_detectors.v.
		if os.getenv('FIXTURE_SMOKE_ONLY') != '' {
			dets = []
		}
	}
	for det in dets {
		s.detector_cases(det)
	}
	if all {
		s.coverage()
		passed, failed := s.pass, s.fail
		if is_windows {
			println('  [SKIP] runner-smoke: not run on Windows (the checks plant shell scripts and use links, a FIFO and file modes)')
			s.skip++
			s.windows_cases()
			s.all_rows(passed, failed, windows_rows)
		} else {
			s.smoke_checks()
			s.all_rows(passed, failed, unix_rows - if os.getuid() == 0 { 1 } else { 0 })
		}
		// Last: it sets and unsets variables, and would otherwise clear one this run was started
		// with before the checks above had seen it.
		s.env_names()
	}
	// On Windows a program that has just ended can hold its folder for a moment longer.
	for _ in 0 .. 50 {
		os.rmdir_all(s.work) or {
			time.sleep(100 * time.millisecond)
			continue
		}
		break
	}
	if os.exists(s.work) {
		eprintln('run_fixtures: could not remove the scratch folder ${s.work}')
	}
	println('=== fixtures: ${s.pass} passed, ${s.fail} failed, ${s.skip} skipped ===')
	for f in s.failures {
		println('  - ${f}')
	}
	return if s.fail > 0 { 1 } else { 0 }
}

exit(main_run(os.args[1..]))
