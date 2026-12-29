#!/usr/bin/env -S v

// Cases for hooks/require_code_review.v, the commit gate. Each case feeds the built gate a
// PreToolUse payload for a Bash or PowerShell call, run in a session folder, and checks whether it
// denies the call and with which words. The repositories are made fresh under the temp folder:
// plain ones, a clone of this repository that stands for the plugin (the gate is copied into its
// bin/, and finds the plugin from its own place), a work tree of each, and a copy of the plugin
// with no git.
//
// Usage: v tests/require_code_review/run.vsh [--results file] [gate binary]
//   gate binary     default bin/require_code_review.exe
//   --results file  also writes one line per case (name, verdict, reason) to compare two runs
//   --only a,b      runs only the gate cases whose names start with one of these (and the two
//                   controls); the setup and the --mark cases still run. For a quick partial run.
// Exits 1 when a case fails, 2 when it cannot start.
//
// A marker the cases need is written by the shell pipeline `git diff HEAD | sha256sum`, not by
// the gate, so that the gate's fingerprint is compared with the system's own; the --mark cases
// compare what the gate writes with that. So the cases need bash (on Windows: Git's).
//
// trace: case c_unmarked: session folder <work>/b, a repo with one changed file and no marker;
//   payload {"cwd":"<work>/b","tool_name":"Bash","tool_input":{"command":"git commit -m x"}};
//   the gate finds `git commit`, names no other folder, so the checkout is <work>/b; its diff is
//   not empty and no marker exists, so it prints a deny whose reason holds "has not passed" and
//   <work>/b; expect() finds "deny" in the output and the two texts in the reason.
// controls: c_marked (same repo after the pipeline wrote the marker) must be allowed, c_unmarked
//   must be denied. The run stops if either is wrong.
import os
import time
import x.json2

const root = os.real_path(os.join_path(@DIR, '..', '..')).replace('\\', '/')

struct T {
mut:
	bash    string
	only    []string
	work    string
	plugin  string // the clone that stands for the plugin
	plain   string // a copy of the plugin with no git
	home    string
	n       int
	fails   int
	results []string
	env     map[string]string // added to the gate's environment
	raw     map[string]string // added after env by exact name, so two spellings can both be there
}

// set_in sets `name` in `env`. On Windows, which reads names without regard to case, every
// other spelling of it goes first. Elsewhere another spelling is another variable and stays.
fn set_in(mut env map[string]string, name string, value string) {
	if os.user_os() == 'windows' {
		for old in env.keys() {
			if old.to_upper() == name.to_upper() {
				env.delete(old)
			}
		}
	}
	env[name] = value
}

// sh runs `script` in bash with `args` as $1.., from `dir`, and returns its exit code and output.
fn (t &T) sh(dir string, script string, args ...string) os.Result {
	mut all := [t.bash, '-c',
		'PATH="/usr/bin:/mingw64/bin:\$PATH"; cd "\$1" || exit 9; shift; ' + script, '_', dir]
	all << args
	return os.exec(all)
}

// must runs `script` in `dir` and stops the run when it fails.
fn (t &T) must(dir string, script string, args ...string) string {
	r := t.sh(dir, script, ...args)
	if r.exit_code != 0 {
		eprintln('setup failed in ${dir}: ${script}\n${r.output}')
		exit(2)
	}
	return r.output.trim_space()
}

// repo makes a git repository at <work>/<name> with one commit and returns its path.
fn (t &T) repo(name string) string {
	d := t.work + '/' + name
	os.mkdir_all(d) or { panic(err) }
	t.must(d, 'git init -q . && git config user.email t@example.com && git config user.name t && git config core.autocrlf false && git config commit.gpgsign false && printf "one\\n" > a.txt && git add . && git commit -qm first')
	return d
}

// pipeline_mark records the marker of the checkout at `d` with the shell pipeline.
fn (t &T) pipeline_mark(d string) {
	t.must(d, 'h() { if command -v sha256sum >/dev/null; then sha256sum; else shasum -a 256; fi; }; git diff HEAD | h | cut -d" " -f1 > "\$(git rev-parse --absolute-git-dir)/.last_code_review"')
}

// marker returns the text of the marker of the checkout at `d`, or '<none>'.
fn (t &T) marker(d string) string {
	gd := t.must(d, 'git rev-parse --absolute-git-dir')
	return os.read_file(gd + '/.last_code_review') or { '<none>' }
}

fn (t &T) unmark(d string) {
	gd := t.must(d, 'git rev-parse --absolute-git-dir')
	os.rm(gd + '/.last_code_review') or {}
}

// payload returns a PreToolUse payload for `command` run by `tool` in `cwd`.
fn payload(tool string, command string, description string, cwd string) string {
	mut tool_input := map[string]json2.Any{}
	tool_input['command'] = json2.Any(command)
	tool_input['description'] = json2.Any(description)
	mut m := map[string]json2.Any{}
	m['session_id'] = json2.Any('t')
	m['cwd'] = json2.Any(cwd)
	m['tool_name'] = json2.Any(tool)
	m['tool_input'] = json2.Any(tool_input)
	return json2.encode(m)
}

// verdict runs the gate of `plugin` on payload `p` in folder `cwd` and returns 'allow' or 'deny',
// the reason, and the exit code. The gate is started directly, with the payload file as its
// stdin, as Claude Code starts it. Output with two decisions is neither, so no row passes it.
fn (t &T) verdict(plugin string, p string, cwd string) (string, string, int) {
	f := t.work + '/payload.json'
	os.write_file(f, p) or { panic(err) }
	mut env := os.environ()
	set_in(mut env, 'HOME', t.home)
	for k, v in t.env {
		set_in(mut env, k, v)
	}
	// The run's own value of each name goes first, or it could stand ahead of them.
	for k in t.raw.keys() {
		set_in(mut env, k, '')
		env.delete(k)
	}
	for k, v in t.raw {
		env[k] = v
	}
	mut process := os.new_process(plugin + '/bin/require_code_review.exe')
	process.set_work_folder(cwd)
	process.set_environment(env)
	process.set_stdin_path(f)
	process.set_redirect_stdio()
	process.run()
	output := process.stdout_slurp()
	errors := process.stderr_slurp()
	process.wait()
	code := process.code
	process.close()
	if !output.contains('"permissionDecision":"deny"') {
		return 'allow', (output + errors).trim_space(), code
	}
	if output.count('"permissionDecision"') != 1 {
		return 'two decisions', output.trim_space(), code
	}
	decoded := json2.decode[json2.Any](output) or { return 'deny', output.trim_space(), code }
	hook := (decoded.as_map()['hookSpecificOutput'] or { json2.Any('') }).as_map()
	return 'deny', (hook['permissionDecisionReason'] or { json2.Any('') }).str(), code
}

// expect_in checks that the gate of `plugin` gives `want` for `command` in session folder `cwd`,
// and that a denial's reason holds every text of `has`.
fn (mut t T) expect_in(plugin string, name string, want string, cwd string, command string, has ...string) {
	tool := if t.n % 2 == 0 { 'Bash' } else { 'PowerShell' }
	t.expect_payload(plugin, name, want, cwd, payload(tool, command, 'd', cwd), ...has)
}

fn (mut t T) expect_payload(plugin string, name string, want string, cwd string, p string, has ...string) {
	if t.only.len > 0 && !name.starts_with('c_') && !t.only.any(name.starts_with(it)) {
		return
	}
	got, reason, code := t.verdict(plugin, p, cwd)
	t.n++
	t.results << '${name}\t${got}\t${reason.replace('\n', '\\n').replace(t.work, '<work>')}'
	mut wrong := []string{}
	if code != 0 {
		wrong << 'exit ${code}'
	}
	if got != want {
		wrong << 'got ${got}, wanted ${want}'
	}
	if got == 'deny' {
		for h in has {
			if !reason.contains(h) {
				wrong << 'the reason lacks "${h}"'
			}
		}
	} else if reason != '' {
		wrong << 'an allow that printed something'
	}
	if wrong.len == 0 {
		println('  ok: ${name}')
	} else {
		println('  FAIL: ${name}: ${wrong.join('; ')}; printed: ${reason}')
		t.fails++
	}
}

// expect_from checks that the plugin clone's gate, started in `hook_dir`, gives `want` for
// `command` run in session folder `cwd` (the payload's cwd). Claude Code starts the hook in the
// project's folder, which in a worktree session is not the session's.
fn (mut t T) expect_from(name string, want string, hook_dir string, cwd string, command string, has ...string) {
	tool := if t.n % 2 == 0 { 'Bash' } else { 'PowerShell' }
	t.expect_payload_from(name, want, hook_dir, payload(tool, command, 'd', cwd), ...has)
}

// expect_payload_from is expect_payload for the plugin clone with the gate started in `hook_dir`.
fn (mut t T) expect_payload_from(name string, want string, hook_dir string, p string, has ...string) {
	t.expect_payload(t.plugin, name, want, hook_dir, p, ...has)
}

// expect is expect_in for the plugin clone.
fn (mut t T) expect(name string, want string, cwd string, command string, has ...string) {
	t.expect_in(t.plugin, name, want, cwd, command, ...has)
}

// stand_in puts the stand-in `git` first on the gate's PATH for the rows that follow, with
// `breaks` as expect_broken takes it, until `env` is cleared.
fn (mut t T) stand_in(breaks string) {
	t.env = {
		'PATH':        t.work + '/shim' + os.path_delimiter + os.getenv('PATH')
		'REAL_GIT':    os.find_abs_path_of_executable('git') or { panic(err) }
		'BREAK':       breaks
		'BREAK_COUNT': t.work + '/broken.count'
	}
}

// expect_broken is expect with a stand-in `git` first on the gate's PATH, which fails each call
// whose arguments hold one of the `|`-separated texts of `breaks`, after letting `skip` of them
// pass. The gate must deny.
fn (mut t T) expect_broken(name string, cwd string, command string, breaks string, skip int, has ...string) {
	count := t.work + '/broken.count'
	os.rm(count) or {}
	t.env = {
		'PATH':        t.work + '/shim' + os.path_delimiter + os.getenv('PATH')
		'REAL_GIT':    os.find_abs_path_of_executable('git') or { panic(err) }
		'BREAK':       breaks
		'BREAK_SKIP':  skip.str()
		'BREAK_COUNT': count
	}
	t.expect(name, 'deny', cwd, command, ...has)
	t.env.clear()
}

// check records a row that is no gate verdict.
fn (mut t T) check(name string, ok bool, detail string) {
	t.n++
	if ok {
		println('  ok: ${name}')
	} else {
		println('  FAIL: ${name}: ${detail}')
		t.fails++
	}
}

// mark_run runs `--mark` with `args` from `cwd` and returns its exit code and output.
fn (t &T) mark_run(cwd string, args ...string) os.Result {
	mut process := os.new_process(t.plugin + '/bin/require_code_review.exe')
	mut all := ['--mark']
	all << args
	process.set_args(all)
	process.set_work_folder(cwd)
	process.set_redirect_stdio()
	process.run()
	output := process.stdout_slurp() + process.stderr_slurp()
	process.wait()
	code := process.code
	process.close()
	return os.Result{
		exit_code: code
		output:    output
	}
}

// git_bash returns Git's own bash on Windows (the `bash` on PATH may be the WSL one), else 'bash'.
fn git_bash() string {
	$if windows {
		mut d := os.exec(['git', '--exec-path']).output.trim_space().replace('\\', '/')
		for _ in 0 .. 5 {
			if os.is_file(d + '/usr/bin/bash.exe') {
				return d + '/usr/bin/bash.exe'
			}
			d = d.all_before_last('/')
		}
	}
	return 'bash'
}

mut t := T{}
mut gate_bin := os.join_path(root, 'bin', 'require_code_review.exe')
mut results_file := ''
mut i := 1
for i < os.args.len {
	match os.args[i] {
		'--only' {
			t.only = os.args[i + 1].split(',')
			i += 2
		}
		'--results' {
			results_file = os.args[i + 1]
			i += 2
		}
		else {
			gate_bin = os.real_path(os.args[i])
			i++
		}
	}
}
t.bash = git_bash()
// git's automatic maintenance, started by a commit or a merge of this suite, rewrites objects
// while the gate reads them, and the gate then denies. It is off for every git started here.
os.setenv('GIT_CONFIG_COUNT', '2', true)
os.setenv('GIT_CONFIG_KEY_0', 'maintenance.auto', true)
os.setenv('GIT_CONFIG_VALUE_0', 'false', true)
os.setenv('GIT_CONFIG_KEY_1', 'gc.auto', true)
os.setenv('GIT_CONFIG_VALUE_1', '0', true)
if !os.is_file(gate_bin) {
	eprintln('no gate binary at ${gate_bin}; build it with: v hooks/build_trace.vsh')
	exit(2)
}
t.work = os.join_path(os.vtmp_dir(), 'gate_test_${os.getpid()}').replace('\\', '/')
os.rmdir_all(t.work) or {}
t.home = t.work + '/home'
os.mkdir_all(t.home) or { panic(err) }
os.mkdir_all(t.work + '/not a repo') or { panic(err) }

// The stand-in git of the expect_broken rows.
os.mkdir_all(t.work + '/shim') or { panic(err) }
os.write_file(t.work + '/shim_git.v', "import os

fn main() {
	line := os.args[1..].join(' ')
	for part in os.getenv('BREAK').split('|') {
		// `empty:<call>` succeeds and prints nothing.
		if part.starts_with('empty:') && line.contains(part.all_after('empty:')) {
			exit(0)
		}
		// `once:<call>` fails the first such call and answers the ones after it.
		if part.starts_with('once:') && line.contains(part.all_after('once:')) {
			counter := os.getenv('BREAK_COUNT')
			if !os.is_file(counter) {
				os.write_file(counter, 'x') or { exit(99) }
				eprintln('fatal: broken by the test')
				exit(128)
			}
		}
		// `locale:<call>` answers that call in another language unless LC_ALL is C.
		if part.starts_with('locale:') && line.contains(part.all_after('locale:'))
			&& os.getenv('LC_ALL') != 'C' {
			eprintln('fatal: keine Antwort in LC_ALL=' + os.getenv('LC_ALL'))
			exit(128)
		}
		// `keeps:<call>` fails that call when the variable lc_all did not arrive as it was set.
		if part.starts_with('keeps:') && line.contains(part.all_after('keeps:'))
			&& os.getenv('lc_all') != 'de_DE' {
			eprintln('fatal: lc_all did not arrive')
			exit(128)
		}
		// `near:<call>` fails that call when a variable named almost like LC_ALL did not arrive.
		if part.starts_with('near:') && line.contains(part.all_after('near:')) {
			for name in ['LC_ALL_KEPT', 'XLC_ALL', 'LC_AL', 'C_ALL'] {
				if os.getenv(name) != 'de_DE' {
					eprintln('fatal: ' + name + ' did not arrive')
					exit(128)
				}
			}
		}
		// `say:<code>:<words>:<call>` ends that call with the code and the words.
		say := part.split(':')
		if say.len == 4 && say[0] == 'say' && line.contains(say[3]) {
			if say[2] != '' {
				eprintln('fatal: ' + say[2])
			}
			exit(say[1].int())
		}
		// `gone:<call>` answers that call as git does and then takes itself off the PATH.
		if part.starts_with('gone:') && line.contains(part.all_after('gone:')) {
			counter := os.getenv('BREAK_COUNT')
			seen := (os.read_file(counter) or { '' }).len
			os.write_file(counter, 'x'.repeat(seen + 1)) or { exit(99) }
			if seen >= os.getenv('BREAK_SKIP').int() {
				os.mv(os.executable(), os.executable() + '.away') or { exit(99) }
			}
		}
		if part != '' && line.contains(part) {
			counter := os.getenv('BREAK_COUNT')
			seen := (os.read_file(counter) or { '' }).len
			os.write_file(counter, 'x'.repeat(seen + 1)) or { exit(99) }
			if seen >= os.getenv('BREAK_SKIP').int() {
				eprintln('fatal: broken by the test')
				exit(128)
			}
		}
	}
	// Not execvp: on Windows the gate would not get the exit status of what it starts.
	mut p := os.new_process(os.getenv('REAL_GIT'))
	p.set_args(os.args[1..])
	p.wait()
	exit(p.code)
}
") or { panic(err) }
shim_name := if os.user_os() == 'windows' { 'git.exe' } else { 'git' }
shim := os.exec([@VEXE, '-o', t.work + '/shim/' + shim_name, t.work + '/shim_git.v'])
if shim.exit_code != 0 {
	eprintln('cannot build the stand-in git: ${shim.output}')
	exit(2)
}

// The plugin: a clone of this repository at its last commit, with a branch that has an upstream.
// `%h` is held at 12 characters here, so a hash a case reads is the one the gate prints. git's
// default length follows the number of objects it counts in the packs. That can change between
// two reads while a commit's background maintenance repacks, and with a multi-pack-index git
// 2.52 and 2.54 count one repository differently. The shell here can run another git than the
// gate does.
t.plugin = t.work + '/plugin'
t.must(t.work, 'git clone -q "\$1" plugin && cd plugin && git config user.email t@example.com && git config user.name t && git config core.autocrlf false && git config commit.gpgsign false && git config core.abbrev 12 && git update-ref refs/remotes/origin/base HEAD && git checkout -q -B t && git branch -q --set-upstream-to=origin/base',
	root)
os.mkdir_all(t.plugin + '/bin') or { panic(err) }
os.cp(gate_bin, t.plugin + '/bin/require_code_review.exe') or { panic(err) }
// The reference check the gate starts in the plugin's repository, built beside the gate.
check_bin := os.dir(gate_bin).replace('\\', '/') + '/check_reference.exe'
if !os.is_file(check_bin) {
	eprintln('no reference check at ${check_bin}; build it with: v hooks/build_trace.vsh')
	exit(2)
}
os.cp(check_bin, t.plugin + '/bin/check_reference.exe') or { panic(err) }
base_commit := t.must(t.plugin, 'git rev-parse HEAD')

// Two plain repositories: `a` stays clean, `b` has one change and no marker.
a := t.repo('a')
b := t.repo('b')
os.write_file(b + '/a.txt', 'one\ntwo\n') or { panic(err) }

println('controls')
t.check('c_no_background_maintenance', t.sh(t.work, 'git config --get maintenance.auto').output.trim_space() == 'false',
	'the git of this suite would start maintenance')
t.pipeline_mark(b)
t.expect('c_marked', 'allow', b, 'git commit -m x')
t.unmark(b)
t.expect('c_unmarked', 'deny', b, 'git commit -m x', 'has not passed', b)
if t.fails > 0 {
	println('a control failed; no other case means anything')
	exit(1)
}

println('which commands are gated (session in a repo with an unreviewed change)')
for name, command in {
	'g_commit':        'git commit -m x'
	'g_push':          'git push'
	'g_two_spaces':    'git  commit'
	'g_config_option': 'git -c user.name=x commit -m x'
	'g_piped':         '\$m | git commit -F -'
	'g_commit_tree':   'git commit-tree x'
	'g_inside_a_word': 'legit push'
	'g_second_line':   'echo hello\ngit commit -m x'
	'g_after_a_tab':   'git\tcommit'
	'g_bare_option':   'git -p commit'
	'g_quoted_option': 'git -c "user.name=a b" push'
	'g_single_quoted': "git -c 'user.name=a b' push"
} {
	t.expect(name, 'deny', b, command, 'has not passed')
}
for name, command in {
	'n_status':      'git status'
	'n_committed':   'git committed'
	'n_long_option': 'git --no-pager commit'
	'n_grep_word':   'git log --grep push'
	'n_no_git':      'echo commit and push'
	'n_pushx':       'git pushx'
	'n_upper_case':  'GIT COMMIT'
	'n_no_space':    'gitcommit'
} {
	t.expect(name, 'allow', b, command)
}
// The whole payload is read, not only the command: the description counts too.
t.expect_payload(t.plugin, 'g_in_the_description', 'deny', b, payload('Bash', 'ls', 'then git commit',
	b), 'has not passed')
// An option's argument, read each way, finds no subcommand that is not there.
for name, command in {
	'n_lone_dash':             'git - commit'
	'n_option_then_other':     'git -c a=b status; echo commit'
	'n_quoted_then_other':     'git -c "a b" status; echo commit'
	'n_argument_letter_again': 'git -c z=1 log; echo z commit'
} {
	t.expect(name, 'allow', b, command)
}
// The gate reads its input as text, so it must stand a text that stops anywhere.
for name, text in {
	'r_ends_after_git_spaces':   'echo commit ; git '
	'r_ends_in_option':          'echo commit ; git -c'
	'r_ends_after_option_space': 'echo commit ; git -c '
	'r_ends_in_argument':        'echo commit ; git -c x'
	'r_unclosed_quote':          ' commit ; git -c "x'
} {
	t.expect_payload(t.plugin, name, 'allow', b, text)
}
t.expect_payload(t.plugin, 'r_ends_in_subcommand', 'deny', b, 'git commit', 'has not passed')
// A payload written on several lines: every line is read.
t.expect_payload(t.plugin, 'g_payload_on_several_lines', 'deny', b, '{\n"tool_input":{"command":"git commit -m x"},\n"x":1\n}',
	'has not passed')
t.expect_payload(t.plugin, 'd_payload_on_several_lines', 'allow', b, '{\n"tool_input":{"command":"cd ${a}; git commit -m x"},\n"x":1\n}')

println('which checkout a command commits to (session in the clean repo, command names the other)')
sp := t.repo('b sp')
os.write_file(sp + '/a.txt', 'changed\n') or { panic(err) }
os.cp_all(b, t.home + '/hb', true) or { panic(err) }
mut forms := {
	'forward':       b
	'backslash':     b.replace('/', '\\')
	'relative':      '../b'
	'double_quoted': '"${b}"'
	'single_quoted': "'${b}'"
}
$if windows {
	forms['msys'] = '/' + b[0..1].to_lower() + b[2..]
}
for form, path in forms {
	t.expect('d_cd_${form}', 'deny', a, 'cd ${path}; git commit -m x', 'has not passed', b)
}
for form, path in {
	'tilde':           '~/hb'
	'home':            '\$HOME/hb'
	'env_home':        '\$env:HOME/hb'
	'env_userprofile': '\$env:USERPROFILE/hb'
	'tilde_backslash': '~\\hb'
} {
	t.expect('d_cd_${form}', 'deny', a, 'cd ${path}; git commit -m x', 'has not passed', '/hb')
}
for word in ['cd', 'chdir', 'pushd', 'sl', 'Set-Location', 'Push-Location', 'CD', 'SET-LOCATION',
	'set-location -Path', 'Set-Location -LiteralPath', 'Push-Location -path'] {
	id := word.replace(' ', '_')
	t.expect('d_${id}', 'deny', a, '${word} ${b}; git commit -m x', 'has not passed', b)
	t.expect('d_${id}_space', 'deny', a, '${word} "${sp}"; git commit -m x', 'has not passed',
		sp)
}
t.expect('d_git_C', 'deny', a, 'git -C ${b} commit -m x', 'has not passed', b)
t.expect('d_git_C_space', 'deny', a, 'git -C "${sp}" commit -m x', 'has not passed', sp)
t.expect('d_git_C_single', 'deny', a, "git -C '${sp}' push", 'has not passed', sp)
t.expect('d_last_one_wins', 'deny', a, 'cd ${a}; cd ${b}; git commit', 'has not passed', b)
t.expect('d_other_tools_C', 'deny', a, 'make -C ${b}; git commit', 'has not passed', b)
t.expect('d_cd_then_and', 'deny', a, 'cd ${b}&&git commit', 'has not passed', b)
t.expect('d_cd_in_parens', 'deny', a, '(cd ${b}); git commit', 'has not passed', b)
t.expect('d_second_line', 'deny', a, 'cd ${b}\ngit commit', 'has not passed', b)
for name, command in {
	'e_last_one_clean':   'cd ${b}; cd ${a}; git commit'
	'e_missing_folder':   'cd ${t.work}/nowhere; git commit'
	'e_not_a_repo':       'cd "${t.work}/not a repo"; git commit'
	'e_lower_c_option':   'git -c ${b} commit'
	'e_part_of_a_word':   'xcd ${b}; git commit'
	'e_abcd':             'abcd ${b}; git commit'
	'e_empty_quotes':     'cd ""; git commit'
	'e_no_closing_quote': 'cd "${b}; git commit'
	'e_path_in_variable': '\$p = "x"; cd \$p; git commit'
} {
	t.expect(name, 'allow', a, command)
}
// The same from the other side: the session is in the changed repo, and a command that names
// the clean one in a way that does not count is still denied for the changed one.
for name, command in {
	'e_digit_before_word':           'echo 9cd ${a}; git commit'
	'e_underscore_before_word':      'echo _cd ${a}; git commit'
	'e_dash_before_word':            'echo -cd ${a}; git commit'
	'e_word_then_no_space':          'echo cd; git commit'
	'e_path_word_is_no_option':      'cd xpath ${a}; git commit'
	'e_dash_then_folder':            'cd - ${a}; git commit'
	'e_option_like_name':            'cd -pathology; git commit'
	'e_named_folder_is_no_checkout': 'cd "${t.work}/not a repo"; git commit'
} {
	t.expect(name, 'deny', b, command, 'has not passed', b)
}
for name, text in {
	'r_folder_word_at_the_end': 'git commit ; cd '
	'r_path_option_at_the_end': 'git commit ; cd -Path '
	'r_quote_at_the_end':       'git commit ; cd "x'
	'r_path_at_the_end':        'git commit ; cd x'
} {
	t.expect_payload(t.plugin, name, 'deny', b, text, 'has not passed', b)
}
t.expect_payload(t.plugin, 'd_first_word_of_the_text', 'allow', b, 'cd ${a}; git commit')
t.expect('d_word_right_after_a_quote', 'allow', b, 'cd "${a}"cd ${b}; git commit')

println("the session's folder, not the hook's (the hook starts in the project, the session works elsewhere)")
// Found 2026-12-12: a session in a worktree of review-tools had its commits checked against the main
// checkout, where the hook runs: its diff was never looked at, and its page was read from main.
hook_inner := t.work + '/hookdir/inner'
os.mkdir_all(hook_inner) or { panic(err) }
t.expect_from('s_session_unreviewed', 'deny', a, b, 'git commit -m x', 'has not passed', b)
if os.user_os() == 'windows' {
	// Claude Code on Windows sends `cwd` with backslashes.
	t.expect_from('s_session_backslash_cwd', 'deny', a, b.replace('/', '\\'), 'git commit -m x',
		'has not passed')
	// A `cwd` spelled as Git Bash writes it, /s/... for S:/...
	t.expect_from('s_session_msys_cwd', 'deny', a, '/' + b[0..1].to_lower() + b[2..],
		'git commit -m x', 'has not passed')
}
if os.user_os() != 'windows' {
	// HOME set but empty (Windows holds no empty variable): bash reads `cd ~` as `cd ''`, which
	// stays where it is, so the earlier `cd` still names the folder.
	saved_home := t.home
	t.home = ''
	t.expect_from('s_empty_home_tilde_stays', 'deny', a, a, 'cd ${b}; cd ~; git commit -m x',
		'has not passed', b)
	t.home = saved_home
}
t.expect_from('s_session_clean', 'allow', b, a, 'git commit -m x')
t.expect_from('s_session_push', 'deny', a, b, 'git push', 'has not passed', b)
t.expect_from('s_named_absolute_wins', 'deny', a, a, 'git -C ${b} commit -m x', 'has not passed',
	b)
t.expect_from('s_relative_cd_from_session', 'deny', hook_inner, t.work, 'cd b; git commit',
	'has not passed', b)
t.expect_from('s_relative_C_from_session', 'deny', hook_inner, a, 'git -C ../b commit -m x',
	'has not passed', b)
t.expect_from('s_session_not_a_repo', 'allow', b, t.work + '/not a repo', 'git commit -m x')
// No session folder, or one that is gone: the hook's own folder, as before.
t.expect_payload_from('s_no_cwd_falls_back', 'deny', b, '{"tool_name":"Bash","tool_input":{"command":"git commit -m x"}}',
	'has not passed', b)
t.expect_from('s_missing_cwd_falls_back', 'deny', b, t.work + '/nowhere', 'git commit -m x',
	'has not passed', b)
t.expect_from('s_relative_without_cwd_from_hook', 'allow', hook_inner, t.work + '/nowhere',
	'cd b; git commit')

println('a folder with no work tree (git push works there, so it is denied, not let through)')
// A bare repository and a linked worktree of `b`, whose git folder is b/.git/worktrees/w_linked.
bare := t.work + '/w_bare.git'
t.must(t.work, 'git init -q --bare w_bare.git')
t.must(b, 'git worktree add -q ../w_linked -b w_linked HEAD')
t.expect_from('w_session_git_folder_commit', 'deny', a, b + '/.git', 'git commit -m x',
	'no work tree', b + '/.git')
t.expect_from('w_session_git_folder_push', 'deny', a, b + '/.git', 'git push', 'no work tree')
t.expect_from('w_session_below_git_folder', 'deny', a, b + '/.git/refs', 'git push',
	'no work tree')
t.expect_from('w_session_linked_git_folder', 'deny', a, b + '/.git/worktrees/w_linked',
	'git push', 'no work tree')
t.expect_from('w_session_bare', 'deny', a, bare, 'git push', 'no work tree', bare)
t.expect_from('w_clean_git_folder', 'deny', b, a + '/.git', 'git push', 'no work tree')
t.expect_from('w_named_cd_git_folder', 'deny', a, a, 'cd ${b}/.git; git push', 'no work tree')
t.expect_from('w_named_C_bare', 'deny', a, a, 'git -C ${bare} push', 'no work tree')
t.expect_from('w_named_relative_git_folder', 'deny', a, b, 'cd .git && git push', 'no work tree')
// Leaving the git folder again: the last folder named is a work tree, which is checked as usual.
t.expect_from('w_git_folder_then_work_tree', 'allow', b, b, 'cd .git; cd ${a}; git push')
t.expect_from('w_linked_work_tree', 'allow', a, t.work + '/w_linked', 'git commit -m x')
$if windows {
	// Paths as Git Bash writes them, and near misses of that shape.
	temp := os.temp_dir().replace('\\', '/').trim_right('/')
	if a.to_lower().starts_with(temp.to_lower() + '/') {
		t.expect('d_cd_msys_tmp', 'allow', b, 'cd /tmp${a[temp.len..]}; git commit')
	} else {
		println('  not run here: d_cd_msys_tmp (the work folder is not under ${temp})')
	}
	t.expect('d_cd_msys_dot', 'allow', b, 'cd /./${a[0..1].to_lower()}${a[2..]}; git commit')
	t.expect('d_cd_two_letter_folder', 'allow', b, 'cd xy/../../a; git commit')
	t.expect('e_cd_root', 'deny', b, 'cd /; git commit', 'has not passed', b)
	t.expect('e_cd_drive_only', 'deny', b, 'cd /${b[0..1].to_lower()}; git commit', 'has not passed',
		b)
}
t.expect('d_then_a_missing_folder', 'allow', b, 'cd ${a}; cd ${t.work}/nowhere; git commit')
t.expect('e_session_not_a_repo', 'allow', t.work + '/not a repo', 'git commit -m x')
t.expect('d_from_no_repo', 'deny', t.work + '/not a repo', 'cd ${b}; git commit', 'has not passed',
	b)

println('the marker and the diff')
m := t.repo('m')
os.mkdir_all(m + '/sub') or { panic(err) }
os.write_file(m + '/a.txt', 'one\ntwo\n') or { panic(err) }
t.pipeline_mark(m)
t.expect('m_marked', 'allow', m, 'git commit -m x')
t.expect('m_marked_push', 'allow', m, 'git push')
t.expect('m_marked_from_subfolder', 'allow', m + '/sub', 'git commit -m x')
os.write_file(m + '/a.txt', 'one\ntwo\nthree\n') or { panic(err) }
t.expect('m_changed_after_the_mark', 'deny', m, 'git commit -m x', 'has not passed', m)
t.pipeline_mark(m)
good := t.marker(m)
gd := t.must(m, 'git rev-parse --absolute-git-dir')
os.write_file(gd + '/.last_code_review', good.trim_space()) or { panic(err) }
t.expect('m_marker_without_line_break', 'allow', m, 'git commit -m x')
os.write_file(gd + '/.last_code_review', good.trim_space() + '\r\n') or { panic(err) }
t.expect('m_marker_with_cr', 'allow', m, 'git commit -m x')
os.write_file(gd + '/.last_code_review', good.trim_space() + '\n\n') or { panic(err) }
t.expect('m_marker_two_line_breaks', 'allow', m, 'git commit -m x')
os.write_file(gd + '/.last_code_review', '') or { panic(err) }
t.expect('m_empty_marker', 'deny', m, 'git commit -m x', 'has not passed')
t.must(m, 'git add a.txt')
t.pipeline_mark(m)
t.expect('m_staged_only', 'allow', m, 'git commit -m x')
t.expect('m_clean_repo_commit', 'allow', a, 'git commit -m x')
t.expect('m_clean_repo_push', 'allow', a, 'git push')
fresh := t.work + '/fresh'
os.mkdir_all(fresh) or { panic(err) }
t.must(fresh, 'git init -q . && printf "x\\n" > new.txt && git add new.txt')
t.expect('m_no_commit_yet', 'allow', fresh, 'git commit -m x')
// A git folder that cannot be written to: the diff cannot be read, and that is no empty diff.
// Not run on Windows (no such mode there) or as root (which may write anyway).
locked := t.repo('locked')
os.write_file(locked + '/a.txt', 'changed\n') or { panic(err) }
t.pipeline_mark(locked)
if os.user_os() != 'windows' && os.getuid() != 0 {
	os.chmod(locked + '/.git', 0o555) or { panic(err) }
	t.expect('m_git_folder_not_writable', 'deny', locked, 'git commit -m x', 'cannot read the diff', locked)
	r0 := t.mark_run(locked)
	t.check('mark_git_folder_not_writable', r0.exit_code == 1 && r0.output.contains('cannot read the diff'),
		'exit ${r0.exit_code}: ${r0.output}')
	os.chmod(locked + '/.git', 0o755) or { panic(err) }
} else {
	println('  not run here: m_git_folder_not_writable, mark_git_folder_not_writable')
}
// Kinds of content: each is marked by the pipeline and must then pass, and fail after one more byte.
kinds := t.repo('kinds')
t.must(kinds, 'printf "a\\r\\nb\\r\\n" > crlf.txt && printf "x\\ny\\n" > end.txt && git add . && git commit -qm second')
for kind, script in {
	'crlf':            'printf "a\\r\\nB\\r\\nc\\r\\n" > crlf.txt'
	'no_final_break':  'printf "x\\ny\\nz" > end.txt'
	'not_utf8':        'printf "caf\\351 \\377\\376\\n" > latin.txt && git add latin.txt'
	'binary':          'printf "a\\000b\\001\\n" > bin.dat && git add bin.dat'
	'large':           'head -c 400000 /dev/urandom | base64 > big.txt && git add big.txt'
	'name_with_space': 'printf "x\\n" > "a b.txt" && git add "a b.txt"'
	'deleted':         'rm a.txt'
} {
	t.must(kinds, script)
	t.pipeline_mark(kinds)
	t.expect('k_${kind}_marked', 'allow', kinds, 'git commit -m x')
	t.must(kinds, 'printf "more\\n" >> grow.txt && git add grow.txt')
	t.expect('k_${kind}_then_changed', 'deny', kinds, 'git commit -m x', 'has not passed')
}
// A work tree keeps its own marker.
t.must(m, 'git worktree add -q ../m_wt -b wt HEAD')
m_wt := t.work + '/m_wt'
os.write_file(m_wt + '/a.txt', 'in the work tree\n') or { panic(err) }
t.expect('w_work_tree_unmarked', 'deny', m_wt, 'git commit -m x', 'has not passed', m_wt)
t.pipeline_mark(m_wt)
t.expect('w_work_tree_marked', 'allow', m_wt, 'git commit -m x')
t.expect('w_named_from_the_main_one', 'allow', m, 'git -C ${m_wt} commit -m x')

println('formatting, with a stand-in compiler at the root of the checkout')
fake_src := t.work + '/fakev.v'
os.write_file(fake_src, "import os\n\nfn main() {\n\ttext := os.read_file(os.args[os.args.len - 1]) or { exit(1) }\n\tif os.args.len > 2 && os.args[1] == 'fmt' && text.contains('UNFORMATTED') {\n\t\tif text.contains('NOISY') {\n\t\t\teprintln('x'.repeat(300000))\n\t\t}\n\t\texit(1)\n\t}\n}\n") or {
	panic(err)
}
fmt_repo := t.repo('fmt')
compiler := fmt_repo + if os.user_os() == 'windows' { '/v.exe' } else { '/v' }
built := os.exec([@VEXE, '-o', compiler, fake_src])
if built.exit_code != 0 {
	eprintln('cannot build the stand-in compiler: ${built.output}')
	exit(2)
}
t.must(fmt_repo, 'printf "v\\nv.exe\\n" > .gitignore && printf "fn old() {}\\n" > old.v && git add .gitignore old.v && git commit -qm second')
os.write_file(fmt_repo + '/good.v', 'fn good() {}\n') or { panic(err) }
t.must(fmt_repo, 'git add good.v')
t.pipeline_mark(fmt_repo)
t.expect('f_formatted', 'allow', fmt_repo, 'git commit -m x')
for name in ['bad.v', 'bad.vsh', 'bad.vv', 'sub dir/bad.v'] {
	os.mkdir_all(os.dir(fmt_repo + '/' + name)) or { panic(err) }
	os.write_file(fmt_repo + '/' + name, '// UNFORMATTED\n') or { panic(err) }
	t.must(fmt_repo, 'git add "\$1"', name)
	t.pipeline_mark(fmt_repo)
	t.expect('f_unformatted_${name.replace(' ', '_').replace('/', '_')}', 'deny', fmt_repo,
		'git commit -m x', "not vfmt'ed:", name, "run 'v fmt -w")
	t.must(fmt_repo, 'git rm -qf "\$1"', name)
}
// A compiler that prints more on stderr than a pipe holds must not stall the gate.
os.write_file(fmt_repo + '/noisy.v', '// UNFORMATTED NOISY\n') or { panic(err) }
t.must(fmt_repo, 'git add noisy.v')
t.pipeline_mark(fmt_repo)
t.expect('f_compiler_prints_much_on_stderr', 'deny', fmt_repo, 'git commit -m x', "not vfmt'ed: noisy.v")
t.must(fmt_repo, 'git rm -qf noisy.v')
os.write_file(fmt_repo + '/note.txt', 'UNFORMATTED\n') or { panic(err) }
t.must(fmt_repo, 'git add note.txt && git rm -q old.v')
t.pipeline_mark(fmt_repo)
t.expect('f_other_files_and_a_deleted_v', 'allow', fmt_repo, 'git commit -m x')
two := t.repo('two_compilers')
os.cp(compiler, two + if os.user_os() == 'windows' { '/vnew.exe' } else { '/vnew' })!
os.write_file(two + '/a.v', '// UNFORMATTED\n')!
os.write_file(two + '/b.v', '// UNFORMATTED\n')!
t.must(two, 'git add a.v b.v')
t.pipeline_mark(two)
t.expect('f_two_files_in_order', 'deny', two, 'git commit -m x', "not vfmt'ed: a.v b.v")
if os.user_os() != 'windows' {
	// `vnew` is asked before `v`, which here accepts everything.
	os.write_file(two + '/v', '#!/bin/sh\nexit 0\n')!
	os.chmod(two + '/v', 0o755)!
	t.expect('f_vnew_before_v', 'deny', two, 'git commit -m x', "run 'vnew fmt -w")
	// A link to nothing is no file to format.
	os.symlink('missing', two + '/gone.v')!
	t.must(two, 'git rm -qf a.v b.v && git add gone.v')
	t.pipeline_mark(two)
	t.expect('f_link_to_nothing', 'allow', two, 'git commit -m x')
}
t.expect_broken('b_changed_files', fmt_repo, 'git commit -m x', 'diff HEAD --name-only', 0,
	'cannot tell', 'diff HEAD --name-only', 'broken by the test')
// No compiler at the root: none at all, a folder named v, and (off Windows) a file v that
// cannot be run. The format check is then left out, and the marker decides.
for name in ['none', 'folder', 'not_executable'] {
	if name == 'not_executable' && os.user_os() == 'windows' {
		println('  not run here: f_no_compiler_not_executable')
		continue
	}
	nc := t.repo('no_compiler_${name}')
	if name == 'folder' {
		os.mkdir_all(nc + '/v') or { panic(err) }
		os.write_file(nc + '/v/keep.txt', 'x\n') or { panic(err) }
	} else if name == 'not_executable' {
		os.write_file(nc + '/v', '#!/bin/sh\nexit 1\n') or { panic(err) }
		os.chmod(nc + '/v', 0o644) or { panic(err) }
	}
	os.write_file(nc + '/b.v', '// UNFORMATTED\n') or { panic(err) }
	t.must(nc, 'git add b.v')
	t.pipeline_mark(nc)
	t.expect('f_no_compiler_${name}', 'allow', nc, 'git commit -m x')
}

println('in the plugin repository: closing keywords')
for name, message in {
	'x_fixes':       'x fixes #12'
	'x_owner_repo':  'Fixes vlang/v#31407'
	'x_colon_paren': 'closed: (#3)'
	'x_bracket':     'resolves [a/b#4]'
	'x_url_pull':    'resolve https://github.com/a/b/pull/3'
	'x_url_issues':  'Close HTTPS://GitHub.com/a-b/c.d/issues/77'
	'x_line_break':  'subject fix\n\n#9 was the report'
	'x_upper':       'FIXED #1'
	'x_semicolon':   'closes;#5'
} {
	t.expect(name, 'deny', t.plugin, 'git commit --allow-empty -m "${message}"', 'closing keyword',
		'in the command: "')
}
t.expect('x_text_of_the_hit', 'deny', t.plugin, 'git commit --allow-empty -m "a fixes   vlang/v#31407 b"',
	'in the command: "fixes vlang/v#31407"')
for name, message in {
	'y_fixing':                  'fixing #12'
	'y_prefix':                  'prefix #12'
	'y_word_between':            'fixes issue #12'
	'y_underscore':              'fix_ #12'
	'y_three_parts':             'closes a/b/c#1'
	'y_no_number':               'fixes #x'
	'y_other_site':              'fixes https://gitlab.com/a/b/pull/3'
	'y_from':                    'fix. From vlang/v#1'
	'y_digit_before':            '9fixes #12'
	'y_underscore_before':       '_fixes #12'
	'y_two_words_then_number':   'resolves abc def#12'
	'y_owner_slash_space':       'fixes abc/ def'
	'y_owner_repo_space_number': 'fixes abc/def 12'
	'y_letter_then_number':      'fixes v12 of it'
	'y_url_no_owner':            'fixes https://github.com//x'
	'y_url_owner_space':         'fixes https://github.com/abc def/pull/12'
	'y_url_repo_missing':        'fixes https://github.com/abc/ x'
	'y_url_repo_space':          'fixes https://github.com/abc/def pull/12'
	'y_url_number_only':         'fixes https://github.com/abc/def/12'
} {
	t.expect(name, 'allow', t.plugin, 'git commit --allow-empty -m "${message}"')
}
t.expect('y_in_another_repo', 'allow', a, 'git commit --allow-empty -m "x fixes #12"')
// Another repository's own skills folder is not the plugin's.
os.mkdir_all(a + '/skills') or { panic(err) }
os.write_file(a + '/skills/x.md', 'x\n') or { panic(err) }
t.expect('y_skills_folder_in_another_repo', 'allow', a, 'git commit -m x')
os.rmdir_all(a + '/skills') or { panic(err) }
t.must(t.plugin, 'git commit -q --allow-empty -m "subject that fixes" -m "vlang/v#77 is where it came from"')
short := t.must(t.plugin, 'git log -1 --format=%h')
t.check('x_hash_is_read_at_the_held_width', short.len == 12, 'got ${short}')
t.expect('x_unpushed_commit', 'deny', t.plugin, 'git push', 'closing keyword', 'commit ${short}: "fixes vlang/v#77"')
t.expect('y_commit_does_not_read_the_log', 'allow', t.plugin, 'git commit --allow-empty -m plain')
t.must(t.plugin, 'git reset -q --hard "\$1"', base_commit)
t.must(t.plugin, 'git commit -q --allow-empty -m "a plain subject"')
t.expect('y_unpushed_plain_commit', 'allow', t.plugin, 'git push')
// Every unpushed commit is read, and every hit in one: the older of two holds both.
t.must(t.plugin, 'git reset -q --hard "\$1"', base_commit)
t.must(t.plugin, 'git commit -q --allow-empty -m "x fixes #5 and closes #6" && git commit -q --allow-empty -m "a later plain one"')
older := t.must(t.plugin, 'git log -1 --format=%h HEAD~1')
t.expect('x_older_unpushed_commit_both_hits', 'deny', t.plugin, 'git push', 'commit ${older}: "fixes #5"',
	'commit ${older}: "closes #6"')
_, push_reason, _ := t.verdict(t.plugin, payload('Bash', 'git push # resolves #9', 'd', t.plugin),
	t.plugin)
t.check('x_push_reports_commits_not_the_command', push_reason.contains('commit ${older}')
	&& !push_reason.contains('in the command'), push_reason)
t.must(t.plugin, 'git reset -q --hard "\$1"', base_commit)
t.expect('x_two_in_the_command', 'deny', t.plugin, 'git commit --allow-empty -m "fixes #5, closes #6"',
	'in the command: "fixes #5"', 'in the command: "closes #6"')
// The hits are listed as they stand: in the command, in one message, and the newer commit first.
in_order := fn (reason string, first string, second string) bool {
	return reason.contains(first) && reason.contains(second)
		&& reason.index(first) or { 0 } < reason.index(second) or { 0 }
}
_, cmd_order, _ := t.verdict(t.plugin, payload('Bash', 'git commit -m "fixes #5, closes #6"',
	'd', t.plugin), t.plugin)
t.check('x_order_in_the_command', in_order(cmd_order, 'fixes #5', 'closes #6'), cmd_order)
t.must(t.plugin, 'git commit -q --allow-empty -m "fixes #1 and closes #2" && git commit -q --allow-empty -m "resolves #3"')
_, log_order, _ := t.verdict(t.plugin, payload('Bash', 'git push', 'd', t.plugin), t.plugin)
t.check('x_order_in_the_log', in_order(log_order, 'resolves #3', 'fixes #1')
	&& in_order(log_order, 'fixes #1', 'closes #2'), log_order)
t.must(t.plugin, 'git reset -q --hard "\$1"', base_commit)
// A text that stops inside a reference.
for name, text in {
	'r_ends_in_keyword':    'git commit -m fixes'
	'r_ends_in_a_name':     'git commit -m fixes abc'
	'r_ends_in_owner_repo': 'git commit -m fixes abc/def'
	'r_ends_in_url_owner':  'git commit -m fixes https://github.com/abc'
	'r_ends_in_url_repo':   'git commit -m fixes https://github.com/abc/def'
} {
	t.expect_payload(t.plugin, name, 'allow', t.plugin, text)
}
t.expect_payload(t.plugin, 'r_ends_in_number', 'deny', t.plugin, 'git commit -m fixes #12', 'closing keyword')
t.must(t.plugin, 'git reset -q --hard "\$1"', base_commit)

println('in the plugin repository: the page and the skills')
skill := t.plugin + '/skills/vreview/SKILL.md'
page := t.plugin + '/reference/code-review-reference.html'
os.write_file(skill, os.read_file(skill)! + '\nanother line\n')!
t.expect('p_skill_changed_page_not', 'deny', t.plugin, 'git commit -m x', 'review docs changed (uncommitted change: skills/vreview/SKILL.md)')
t.expect('p_same_for_a_push', 'deny', t.plugin, 'git push', 'review docs changed')
os.write_file(page, os.read_file(page)! + '\n<!-- touched -->\n')!
t.expect('p_both_changed_unmarked', 'deny', t.plugin, 'git commit -m x', 'has not passed')
t.pipeline_mark(t.plugin)
t.expect('p_both_changed_marked', 'allow', t.plugin, 'git commit -m x')
t.expect('p_rev_not_on_the_page', 'deny', t.plugin, 'git commit -m "vreview: rev 99999 - x"',
	'not in step', 'this change is rev 99999')
// The checker's own lines and nothing else: a tool it could not start adds a line of its own.
rev_cmd := 'git commit -m "vreview: rev 99999 - x"'
_, rev_reason, _ := t.verdict(t.plugin, payload('Bash', rev_cmd, 'd', t.plugin), t.plugin)
t.check('p_rev_message_holds_only_checker_lines', rev_reason.split_into_lines()#[1..].all(it.starts_with('- '))
	&& !rev_reason.contains('review docs changed'),
	rev_reason)
t.check('p_no_empty_line_after_the_checker_lines', !rev_reason.ends_with('\n'), rev_reason)
// With no reference check beside the gate, a commit in the plugin's repository is denied: a
// check that did not run is not one that passed. The same commit is allowed with it back.
os.mv(t.plugin + '/bin/check_reference.exe', t.plugin + '/bin/check_reference.away')!
t.expect('p_no_reference_check_built', 'deny', t.plugin, 'git commit -m x', 'not in step',
	'the reference check is not built', 'v hooks/build_trace.vsh')
os.write_file(t.plugin + '/bin/check_reference.exe', 'not a program')!
t.expect('p_reference_check_that_cannot_start', 'deny', t.plugin, 'git commit -m x', 'not in step')
os.rm(t.plugin + '/bin/check_reference.exe')!
// A check that ends with a failure and says nothing is still a failed check.
os.write_file(t.work + '/silent.v', 'fn main() {\n\texit(3)\n}\n')!
silent := os.exec([@VEXE, '-o', t.plugin + '/bin/check_reference.exe', t.work + '/silent.v'])
if silent.exit_code != 0 {
	eprintln('cannot build the stand-in check: ${silent.output}')
	exit(2)
}
t.expect('p_reference_check_that_fails_in_silence', 'deny', t.plugin, 'git commit -m x', 'not in step',
	'the reference check ended with exit 3 and no message')
// Windows can hold a program that has just ended for a moment.
for _ in 0 .. 100 {
	os.rm(t.plugin + '/bin/check_reference.exe') or {
		time.sleep(50 * time.millisecond)
		continue
	}
	break
}
os.mv(t.plugin + '/bin/check_reference.away', t.plugin + '/bin/check_reference.exe')!
t.expect('p_reference_check_back', 'allow', t.plugin, 'git commit -m x')
t.must(t.plugin, 'git reset -q --hard "\$1"', base_commit)
t.unmark(t.plugin)
os.write_file(t.plugin + '/detectors/detect_zz_new.v', 'fn main() {}\n')!
t.expect('p_new_detector', 'deny', t.plugin, 'git commit -m x', 'review docs changed (uncommitted change: detectors/detect_zz_new.v)')
os.rm(t.plugin + '/detectors/detect_zz_new.v')!
os.write_file(t.plugin + '/detectors/detect_zz_new.bin', 'x')!
t.expect('p_other_new_file_in_detectors', 'allow', t.plugin, 'git commit -m x')
os.rm(t.plugin + '/detectors/detect_zz_new.bin')!
os.write_file(skill, os.read_file(skill)! + '\nanother line\n')!
detector := t.plugin + '/detectors/run_detectors.v'
os.write_file(detector, os.read_file(detector)! + '\n// touched\n')!
t.expect('p_first_changed_file_is_named', 'deny', t.plugin, 'git commit -m x',
	'(uncommitted change: detectors/run_detectors.v)')
t.must(t.plugin, 'git reset -q --hard "\$1"', base_commit)
os.write_file(skill, os.read_file(skill)! + '\nanother line\n')!
t.must(t.plugin, 'git commit -qam "a skill change with no page change"')
late := t.must(t.plugin, 'git log -1 --format=%h')
t.expect('p_skill_commit_after_the_page', 'deny', t.plugin, 'git push', 'commit ${late} touched skills/ or detectors/ after the last change to reference/code-review-reference.html')
t.must(t.plugin, 'git reset -q --hard "\$1"', base_commit)
// CI checks a pull request on the merge of its branch into main, so the merges below are the
// shapes CI sees. A merge only joins commits: the check reads the commits it brought in, one by
// one. The branch commits are dated 2001 so that each merge is made later than they are, as on
// CI; with every commit in one second git lists no merge as a change, and the first case below
// passed under the gate of rev 151 too, which denied it on CI.
// The branch's last commit changes the skill and the page together: in step.
t.must(t.plugin, 'git checkout -q -b pmerge')
os.write_file(skill, os.read_file(skill)! + '\nfirst merged line\n')!
t.must(t.plugin, 'GIT_COMMITTER_DATE=2001-01-01T00:00:01 git commit -qam "a skill change"')
os.write_file(skill, os.read_file(skill)! + '\nsecond merged line\n')!
os.write_file(page, os.read_file(page)! + '<!-- merged -->\n')!
t.must(t.plugin, 'GIT_COMMITTER_DATE=2001-01-01T00:00:02 git commit -qam "a skill change with its page change"')
t.must(t.plugin, 'git checkout -q t && git merge -q --no-ff -m "merge pmerge" pmerge && git branch -q -D pmerge')
t.expect('p_merge_of_a_skill_and_page_change', 'allow', t.plugin, 'git push')
t.must(t.plugin, 'git reset -q --hard "\$1"', base_commit)
// The branch ends with a skill change after its page change: the merge brings in a late commit.
for late_i, ends_late in [false, true] {
	t.must(t.plugin, 'git checkout -q -b pmerge')
	if ends_late {
		os.write_file(skill, os.read_file(skill)! + '\nan early line\n')!
		t.must(t.plugin, 'GIT_COMMITTER_DATE=2001-01-01T00:00:01 git commit -qam "an early skill change"')
	}
	os.write_file(skill, os.read_file(skill)! + '\na paired line\n')!
	os.write_file(page, os.read_file(page)! + '<!-- paired -->\n')!
	t.must(t.plugin, 'GIT_COMMITTER_DATE=2001-01-01T00:00:02 git commit -qam "a skill change with its page change"')
	os.write_file(skill, os.read_file(skill)! + '\na late line\n')!
	t.must(t.plugin, 'GIT_COMMITTER_DATE=2001-01-01T00:00:03 git commit -qam "a late skill change"')
	late_in_branch := t.must(t.plugin, 'git log -1 --format=%h')
	t.must(t.plugin, 'git checkout -q t && git merge -q --no-ff -m "merge pmerge" pmerge && git branch -q -D pmerge')
	t.expect('p_merge_of_a_branch_ending_late_${late_i}', 'deny', t.plugin, 'git push',
		'commit ${late_in_branch} touched skills/ or detectors/ after the last change to reference/code-review-reference.html')
	t.must(t.plugin, 'git reset -q --hard "\$1"', base_commit)
}
// Main, in step, merged into a feature branch whose skill change has no page change.
t.must(t.plugin, 'git checkout -q -b pfeature')
os.write_file(skill, os.read_file(skill)! + '\na feature line\n')!
t.must(t.plugin, 'GIT_COMMITTER_DATE=2001-01-01T00:00:01 git commit -qam "a feature skill change"')
feature_late := t.must(t.plugin, 'git log -1 --format=%h')
t.must(t.plugin, 'git checkout -q t')
os.write_file(skill, 'a main line\n' + os.read_file(skill)!)!
os.write_file(page, '<!-- main -->\n' + os.read_file(page)!)!
t.must(t.plugin, 'GIT_COMMITTER_DATE=2001-01-01T00:00:02 git commit -qam "a main skill change with its page change"')
t.must(t.plugin, 'git checkout -q pfeature && git merge -q --no-ff -m "merge t" t')
t.expect('p_main_merged_into_a_feature_out_of_step', 'deny', t.plugin, 'git push',
	'commit ${feature_late} touched skills/ or detectors/ after the last change to reference/code-review-reference.html')
// The same push with one git call failing: the gate cannot tell, so it denies. Without its check
// of that call the gate allows in silence, or answers without it.
for name, call in {
	'b_top':       'rev-parse --show-toplevel'
	'b_git_dir':   'rev-parse --absolute-git-dir'
	'b_upstream':  'rev-parse --verify @{upstream}'
	'b_page_log':  'log -1 --format=%H'
	'b_rev_list':  'rev-list -1'
	'b_late_name': 'log -1 --format=%h'
	'b_has_head':  'log -1 --format=%T'
} {
	t.expect_broken(name, t.plugin, 'git push', call, 0, 'cannot tell', call, 'broken by the test')
}
// Asked of the session's checkout or the plugin's folder first, then of the other, here one.
for skip in 0 .. 2 {
	t.expect_broken('b_inside_${skip}', t.plugin, 'git push',
		'/plugin rev-parse --is-inside-work-tree', skip, 'cannot tell', '--is-inside-work-tree')
	t.expect_broken('b_common_dir_${skip}', t.plugin, 'git push',
		'/plugin rev-parse --path-format=absolute --git-common-dir', skip, 'cannot tell',
		'--git-common-dir')
}
t.must(t.plugin, 'git checkout -q t && git branch -q -D pfeature')
t.must(t.plugin, 'git reset -q --hard "\$1"', base_commit)
t.must(t.plugin, 'git worktree add -q ../plugin_wt -b pwt HEAD')
plugin_wt := t.work + '/plugin_wt'
os.write_file(plugin_wt + '/skills/vreview/SKILL.md', os.read_file(skill)! + '\nin a work tree\n')!
t.expect('p_work_tree_of_the_plugin', 'deny', plugin_wt, 'git commit -m x', 'review docs changed (uncommitted change: skills/vreview/SKILL.md)')
// The reference check is the plugin's program, and what it checks is the work tree committed to.
os.write_file(plugin_wt + '/skills/vreview/SKILL.md', os.read_file(skill)! + '\nret $4 in a work tree\n')!
t.expect('p_work_tree_is_what_the_reference_check_reads', 'deny', plugin_wt, 'git commit -m x',
	'skills/vreview/SKILL.md:', 'has a $ and a digit')
t.expect('p_work_tree_keyword', 'deny', a, 'cd ${plugin_wt}; git commit -m "fixes #1"', 'closing keyword')
t.expect('p_clean_plugin', 'allow', t.plugin, 'git commit -m x')
t.expect('p_rev_word_without_a_number', 'allow', t.plugin, 'git commit --allow-empty -m "vreview: rev next"')
// The unpushed messages read are those of the work tree pushed from, not the plugin checkout's.
t.must(plugin_wt, 'git checkout -q -- . && git branch -q --set-upstream-to=t && git commit -q --allow-empty -m "fixes #1"')
t.expect('p_work_tree_unpushed_keyword', 'deny', plugin_wt, 'git push', 'closing keyword')
// So is the branch asked about: one with no commit has no page history, whatever the plugin has.
t.must(plugin_wt, 'git reset -q --hard HEAD~1 && git branch -q --unset-upstream && git checkout -q --orphan w_orphan')
t.expect('p_work_tree_on_an_orphan_branch', 'allow', plugin_wt, 'git commit -m x')
t.must(plugin_wt, 'git checkout -q -f pwt')

println('a git call that fails, in the plugin and outside it')
os.write_file(skill, os.read_file(skill)! + '\nan uncommitted line\n')!
t.expect_broken('b_status_tracked', t.plugin, 'git commit -m x', 'untracked-files=no -- skills', 0,
	'cannot tell', 'untracked-files=no -- skills')
t.expect_broken('b_status_page', t.plugin, 'git commit -m x', 'untracked-files=no -- reference', 0,
	'cannot tell', 'untracked-files=no -- reference')
t.must(t.plugin, 'git reset -q --hard "\$1"', base_commit)
os.write_file(t.plugin + '/detectors/detect_zz_new.v', 'fn main() {}\n')!
t.expect_broken('b_status_new', t.plugin, 'git commit -m x', 'untracked-files=all', 0, 'cannot tell',
	'untracked-files=all')
os.rm(t.plugin + '/detectors/detect_zz_new.v')!
t.must(t.plugin, 'git commit -q --allow-empty -m "fixes #1"')
t.expect_broken('b_unpushed_upstream', t.plugin, 'git push', 'rev-parse --verify @{upstream}', 0,
	'cannot tell', '@{upstream}')
t.expect_broken('b_unpushed_log', t.plugin, 'git push', '@{upstream}..HEAD', 0, 'cannot tell',
	'@{upstream}..HEAD')
// A git that cannot be started ends with exit 1 and words on macOS; that is no answer.
t.expect_broken('b_unpushed_upstream_exit_1_with_words', t.plugin, 'git push',
	'say:1:could not start git:rev-parse --verify @{upstream}', 0, 'cannot tell', '@{upstream}',
	'could not start git')
// A git that a signal ends says nothing.
t.expect_broken('b_unpushed_upstream_killed', t.plugin, 'git push',
	'say:137::rev-parse --verify @{upstream}', 0, 'cannot tell', '@{upstream}', 'exit 137')
// git's words for "no upstream" count only with its exit code.
for code in [1, 129] {
	t.expect_broken('b_no_upstream_words_exit_${code}', t.plugin, 'git push',
		'say:${code}:no upstream configured for branch:rev-parse --verify @{upstream}', 0,
		'cannot tell', '@{upstream}')
}
// A broken upstream ref gets the same words from git as a deleted one, and the push goes through:
// a known limit, which this row holds still so that a change to it is seen.
upstream_ref := t.must(t.plugin, 'git rev-parse --git-path refs/remotes/origin/base')
os.write_file(if os.is_abs_path(upstream_ref) {
	upstream_ref
} else {
	t.plugin + '/' + upstream_ref
}, 'junk\n')!
t.expect('n_broken_upstream_ref_allows', 'allow', t.plugin, 'git push')
t.must(t.plugin, 'git update-ref refs/remotes/origin/base "\$1" 2>/dev/null || { rm -f "\$(git rev-parse --git-path refs/remotes/origin/base)" && git update-ref refs/remotes/origin/base "\$1"; }',
	base_commit)
t.must(t.plugin, 'git reset -q --hard "\$1"', base_commit)
br := t.repo('br')
os.write_file(br + '/a.txt', 'one\ntwo\n')!
t.expect_broken('b_named_folder', a, 'cd ${br}; git commit -m x',
	'/br rev-parse --is-inside-work-tree', 0, 'cannot tell', 'rev-parse --is-inside-work-tree')
t.expect_broken('b_diff_and_head', br, 'git commit -m x',
	'diff HEAD --output|log -1 --format=%T', 0, 'cannot read the diff')
// Each answer needs both its exit code and its words, here with one of the two wrong.
for code in [1, 129] {
	t.expect_broken('b_no_repo_words_exit_${code}', t.plugin, 'git push',
		'say:${code}:not a git repository:rev-parse --is-inside-work-tree', 0, 'cannot tell',
		'not a git repository\nRetry')
	t.expect_broken('b_no_commit_words_exit_${code}', t.plugin, 'git push',
		'say:${code}:does not have any commits yet:log -1 --format=%T', 0,
		'cannot tell', 'log -1 --format=%T')
}
// The same call asked before the unpushed messages are read, failing that once: the push is not
// let through on the command's text alone.
t.expect_broken('b_has_commit_of_a_push', t.plugin, 'git push', 'once:log -1 --format=%T', 0,
	'cannot tell', 'log -1 --format=%T')
// A HEAD that git really cannot read: a branch ref that holds no commit id.
brk := t.work + '/broken head'
os.mkdir_all(brk)!
t.must(brk, 'git init -q . && git -c user.name=t -c user.email=t@example.com commit -q --allow-empty -m one && echo junk >".git/$(git symbolic-ref HEAD)"')
t.expect('b_broken_head', 'deny', brk, 'git commit -m x', 'cannot read the diff')
// git is gone from the PATH, from the start and partway through.
os.mkdir_all(t.work + '/no git')!
t.env = {
	'PATH': t.work + '/no git'
}
t.expect('b_no_git', 'deny', br, 'git commit -m x', 'cannot tell', 'git is not on PATH')
t.env.clear()
for name, at in {
	'b_git_gone_before_top':      ['rev-parse --is-inside-work-tree', '0', 'show-toplevel']
	'b_git_gone_before_upstream': ['--git-common-dir', '1', 'verify @{upstream}']
} {
	shim_path := t.work + '/shim/' + shim_name
	count := t.work + '/broken.count'
	os.rm(count) or {}
	t.env = {
		'PATH':        t.work + '/shim'
		'REAL_GIT':    os.find_abs_path_of_executable('git') or { panic(err) }
		'BREAK':       'gone:' + at[0]
		'BREAK_SKIP':  at[1]
		'BREAK_COUNT': count
	}
	t.expect(name, 'deny', t.plugin, 'git push', 'cannot tell', at[2], 'git is not on PATH')
	t.env.clear()
	// With --only the row may not have run, and then the stand-in is still in place.
	if os.is_file(shim_path + '.away') {
		os.mv(shim_path + '.away', shim_path) or { panic(err) }
	}
}
// A git that succeeds and prints nothing where a true answer is never empty.
t.stand_in('empty:rev-parse --show-toplevel')
t.expect('b_empty_top', 'deny', br, 'git commit -m x', 'cannot tell', 'printed nothing')
t.stand_in('empty:rev-parse --absolute-git-dir')
t.expect('b_empty_git_dir', 'deny', br, 'git commit -m x', 'cannot tell', 'printed nothing')
t.stand_in('empty:--git-common-dir')
t.expect('b_empty_common_dir_elsewhere', 'deny', a, 'git commit --allow-empty -m "fixes #12"',
	'cannot tell', 'printed nothing')
for skip_folder in ['/plugin rev-parse', '/a rev-parse'] {
	t.stand_in('empty:${skip_folder} --path-format=absolute --git-common-dir')
	t.expect('b_empty_common_dir_of_${skip_folder.all_after('/').all_before(' ')}', 'deny', a,
		'git commit --allow-empty -m "x"', 'cannot tell', 'printed nothing')
}
// The plugin's own folder is asked too.
t.stand_in('empty:--git-common-dir')
t.expect('b_empty_common_dir_in_the_plugin', 'deny', t.plugin,
	'git commit --allow-empty -m "fixes #12"', 'cannot tell', 'printed nothing')
t.env.clear()

// On Windows V ends the whole program when a program cannot be started, so a file that is no
// program stands for git, and for the compiler, here.
if os.user_os() == 'windows' {
	cut := t.work + '/cut short'
	os.mkdir_all(cut)!
	os.write_file(cut + '/git.exe', 'not a program\n')!
	path := os.getenv('PATH')
	t.env = {
		'PATH': cut + os.path_delimiter + path
	}
	t.expect('w_git_cannot_start', 'deny', br, 'git commit -m x', 'ended before it could decide')
	t.expect('w_git_cannot_start_push', 'deny', t.plugin, 'git push', 'ended before it could decide')
	t.expect('w_git_cannot_start_other_command', 'allow', br, 'ls')
	t.env.clear()
	before := t.marker(b)
	os.setenv('PATH', cut + os.path_delimiter + path, true)
	marked := t.mark_run(b)
	checked := os.exec([t.plugin + '/bin/check_reference.exe', t.plugin, ''])
	os.setenv('PATH', path, true)
	t.check('w_mark_cannot_start_git', marked.exit_code == 1 && t.marker(b) == before,
		'exit ${marked.exit_code}: ${marked.output}')
	t.check('w_check_reference_cannot_start_git', checked.exit_code != 0,
		'exit ${checked.exit_code}: ${checked.output}')
	// A compiler at the root of the checkout that cannot be started.
	bad := t.repo('badv')
	os.write_file(bad + '/v.exe', 'not a program\n')!
	os.write_file(bad + '/x.v', 'fn main() {}\n')!
	t.must(bad, 'git add x.v')
	t.expect('w_compiler_cannot_start', 'deny', bad, 'git commit -m x', 'ended before it could decide')
}

println('the answers of git that are no and no failure')
unborn := t.work + '/unborn'
os.mkdir_all(unborn)!
t.must(unborn, 'git init -q .')
os.write_file(unborn + '/a.txt', 'x\n')!
t.must(unborn, 'git add a.txt')
t.expect('n_no_commit_yet', 'allow', unborn, 'git commit -m x')
t.must(t.plugin, 'git checkout -q -b pnoup')
t.expect('n_no_upstream', 'allow', t.plugin, 'git push')
// The gate asks git for English words with LC_ALL=C. The parent here has the variable too, in
// the same spelling and in another one, which on Windows is the same variable.
// A name set after it keeps it from being the last one the gate looks at.
for spelling in ['LC_ALL', 'lc_all'] {
	t.stand_in('locale:log -1 --format=%T')
	t.env[spelling] = 'de_DE'
	t.env['ZZ_AFTER'] = '1'
	t.expect('n_env_no_commit_${spelling}', 'allow', unborn, 'git commit -m x')
	t.stand_in('locale:rev-parse --verify @{upstream}')
	t.env[spelling] = 'de_DE'
	t.env['ZZ_AFTER'] = '1'
	t.expect('n_env_no_upstream_${spelling}', 'allow', t.plugin, 'git push')
}
// The parent can hold two other spellings at once, and both have to go.
t.stand_in('locale:log -1 --format=%T')
t.raw = {
	'lc_all': 'de_DE'
	'Lc_All': 'de_DE'
}
t.expect('n_env_two_spellings', 'allow', unborn, 'git commit -m x')
t.raw.clear()
// Only that name goes: one that starts with it, ends with it, or is its start or its end stays.
t.stand_in('near:log -1 --format=%T')
for name in ['LC_ALL_KEPT', 'XLC_ALL', 'LC_AL', 'C_ALL'] {
	t.env[name] = 'de_DE'
}
t.expect('n_env_near_names_kept', 'allow', unborn, 'git commit -m x')
// set_in puts HOME and a row's variables over the run's own: a name only like the one set
// stays, and another spelling of it goes on Windows alone.
mut sample := {
	'hOmE':      'other'
	'HOMEDRIVE': 'kept'
	'XHOME':     'kept'
	'HOM':       'kept'
	'OME':       'kept'
}
mut wanted := sample.clone()
if os.user_os() == 'windows' {
	wanted.delete('hOmE')
}
wanted['HOME'] = 'set'
set_in(mut sample, 'HOME', 'set')
t.check('n_env_set_in_only_that_name', sample == wanted, 'got ${sample}, wanted ${wanted}')
if os.user_os() != 'windows' {
	t.stand_in('keeps:log -1 --format=%T')
	t.env['lc_all'] = 'de_DE'
	t.expect('n_env_other_name_kept', 'allow', unborn, 'git commit -m x')
}
t.env.clear()
// Tracing adds lines to stderr around the answer.
t.env = {
	'GIT_TRACE': '1'
}
t.expect('n_no_upstream_traced', 'allow', t.plugin, 'git push')
t.expect('n_no_commit_traced', 'allow', unborn, 'git commit -m x')
t.env.clear()
t.must(t.plugin, 'git branch -q --set-upstream-to=t && git branch -q -m t tmoved')
t.expect('n_upstream_gone', 'allow', t.plugin, 'git push')
t.must(t.plugin, 'git branch -q -m tmoved t && git config remote.bare.url /nowhere && git config branch.pnoup.remote bare && git config branch.pnoup.merge refs/heads/nowhere')
t.expect('n_upstream_not_stored', 'allow', t.plugin, 'git push')
t.must(t.plugin, 'git config --unset branch.pnoup.remote && git config --unset branch.pnoup.merge && git config --unset remote.bare.url')
t.must(t.plugin, 'git checkout -q --detach')
t.expect('n_detached_head', 'allow', t.plugin, 'git push')
t.must(t.plugin, 'git checkout -q --orphan porphan')
t.expect('n_orphan_branch_pushed', 'allow', t.plugin, 'git push')
t.expect('n_orphan_branch_of_the_plugin', 'allow', t.plugin, 'git commit -m x')
// A branch with no commit can have an upstream all the same; there is nothing unpushed to read.
t.must(t.plugin, 'git config branch.porphan.remote origin && git config branch.porphan.merge refs/heads/base && git rev-parse -q --verify "@{upstream}"')
t.expect('n_orphan_branch_with_an_upstream', 'allow', t.plugin, 'git push')
t.must(t.plugin, 'git config --unset branch.porphan.remote && git config --unset branch.porphan.merge')
t.must(t.plugin, 'git checkout -q -f t && git branch -q -D pnoup')
// git may say "not a git repository", or that a branch has no commit, in the user's language; the
// gate asks for both in English.
t.env = {
	'LANGUAGE': 'de'
	'LANG':     'de_DE.UTF-8'
	'LC_ALL':   'de_DE.UTF-8'
}
t.expect('n_not_a_repo_in_german', 'allow', t.work + '/not a repo', 'git commit -m x')
t.expect('n_no_commit_in_german', 'allow', unborn, 'git commit -m x')
t.must(t.plugin, 'git checkout -q -b pgerman')
t.expect('n_no_upstream_in_german', 'allow', t.plugin, 'git push')
t.env.clear()
t.must(t.plugin, 'git checkout -q t && git branch -q -D pgerman')

println('a copy of the plugin with no git: the page against file times, in every checkout')
t.plain = t.work + '/plain'
for d in ['bin', 'hooks', 'reference', 'skills/vreview', 'detectors'] {
	os.mkdir_all(t.plain + '/' + d)!
}
os.cp(gate_bin, t.plain + '/bin/require_code_review.exe')!
plain_page := t.plain + '/reference/code-review-reference.html'
plain_skill := t.plain + '/skills/vreview/SKILL.md'
plain_detector := t.plain + '/detectors/detect_x.v'
os.write_file(plain_page, 'page')!
os.write_file(plain_skill, 'skill')!
os.write_file(plain_detector, 'fn main() {}')!
now := int(time.now().unix())
os.utime(plain_page, now - 100, now - 100)!
os.utime(plain_skill, now - 200, now - 200)!
os.utime(plain_detector, now - 200, now - 200)!
t.expect_in(t.plain, 'q_page_is_newest', 'allow', a, 'git commit -m x')
os.utime(plain_skill, now - 50, now - 50)!
t.expect_in(t.plain, 'q_skill_is_newer', 'deny', a, 'git commit -m x', 'SKILL.md is newer than the HTML')
_, plain_reason, _ := t.verdict(t.plain, payload('Bash', 'git commit -m x', 'd', a), a)
t.check('q_no_empty_line_after_the_reason', !plain_reason.ends_with('\n'), plain_reason)
os.utime(plain_skill, now - 200, now - 200)!
os.utime(plain_detector, now - 50, now - 50)!
t.expect_in(t.plain, 'q_detector_is_newer', 'deny', a, 'git commit -m x', 'detect_x.v is newer than the HTML')
os.utime(plain_detector, now - 200, now - 200)!
t.expect_in(t.plain, 'q_no_keyword_check_outside_the_repo', 'allow', a, 'git commit --allow-empty -m "fixes #1"')
// The corpus file counts by its time too, and a copy with no page checks nothing.
plain_misses := t.plain + '/reference/code-review-misses.md'
os.write_file(plain_misses, 'rows')!
os.utime(plain_misses, now - 300, now - 300)!
t.expect_in(t.plain, 'q_corpus_is_older', 'allow', a, 'git commit -m x')
os.utime(plain_misses, now - 50, now - 50)!
t.expect_in(t.plain, 'q_corpus_is_newer', 'deny', a, 'git commit -m x', 'code-review-misses.md is newer than the HTML')
os.rm(plain_page)!
t.expect_in(t.plain, 'q_no_page_checks_nothing', 'allow', a, 'git commit -m x')

println('--mark writes what the pipeline writes')
for name, d in {
	'kinds':     kinds
	'work_tree': m_wt
	'plugin':    t.plugin
} {
	t.pipeline_mark(d)
	want := t.marker(d)
	t.unmark(d)
	r := t.mark_run(d)
	t.check('mark_${name}', r.exit_code == 0 && t.marker(d) == want && r.output.contains(want.trim_space()),
		'exit ${r.exit_code}, wrote "${t.marker(d).trim_space()}", the pipeline "${want.trim_space()}", printed: ${r.output}')
}
t.pipeline_mark(m)
want_m := t.marker(m)
t.unmark(m)
r1 := t.mark_run(m + '/sub')
t.check('mark_from_a_subfolder', r1.exit_code == 0 && t.marker(m) == want_m, 'exit ${r1.exit_code}: ${r1.output}')
t.unmark(m)
r2 := t.mark_run(t.work + '/not a repo', m)
t.check('mark_a_named_folder', r2.exit_code == 0 && t.marker(m) == want_m && r2.output.contains(m),
	'exit ${r2.exit_code}: ${r2.output}')
r3 := t.mark_run(t.work + '/not a repo')
t.check('mark_outside_a_repo', r3.exit_code == 1 && r3.output.contains('no git checkout')
	&& os.ls(t.work + '/not a repo')!.len == 0, 'exit ${r3.exit_code}: ${r3.output}')
t.pipeline_mark(a)
want_a := t.marker(a)
t.unmark(a)
r4 := t.mark_run(a)
t.check('mark_nothing_uncommitted', r4.exit_code == 0 && t.marker(a) == want_a
	&& r4.output.contains('nothing uncommitted'), 'exit ${r4.exit_code}: ${r4.output}')
t.unmark(b)
// Any other argument is no --mark: the gate reads its payload and writes no marker.
other := os.join_path(t.work, 'no payload.json')
os.write_file(other, '{}')!
mut gate := os.new_process(t.plugin + '/bin/require_code_review.exe')
gate.set_args(['other'])
gate.set_work_folder(b)
gate.set_stdin_path(other)
gate.set_redirect_stdio()
gate.run()
said := gate.stdout_slurp() + gate.stderr_slurp()
gate.wait()
t.check('mark_only_when_asked', gate.code == 0 && said == '' && t.marker(b) == '<none>',
	'exit ${gate.code}, marker "${t.marker(b)}", printed: ${said}')
gate.close()
t.mark_run(b)
t.expect('mark_then_the_gate_allows', 'allow', b, 'git commit -m x')
t.check('mark_leaves_no_other_file', t.must(b, 'git status --porcelain --ignored') == 'M a.txt',
	t.must(b, 'git status --porcelain --ignored'))
// git set to colour every diff: the gate and --mark agree with each other, and the pipeline's
// marker, of the coloured diff, is refused (a stated difference from the shell gate).
t.must(b, 'git config color.ui always')
t.unmark(b)
t.mark_run(b)
t.expect('mark_with_colour_always', 'allow', b, 'git commit -m x')
t.pipeline_mark(b)
t.expect('m_pipeline_marker_with_colour_always', 'deny', b, 'git commit -m x', 'has not passed')
t.must(b, 'git config --unset color.ui')

if results_file != '' {
	os.write_file(results_file, t.results.join('\n') + '\n')!
}
os.rmdir_all(t.work) or {}
println('${t.n} cases, failures: ${t.fails}')
if t.fails > 0 {
	exit(1)
}
