#!/usr/bin/env -S v

// Cases for hooks/check_scripts.vsh, each on a scratch repository with one commit. Every case
// checks the exit code and all of stdout and stderr.
//
// Usage: v tests/check_scripts/run.vsh      (from anywhere; exits 1 when a case fails)
//
// The check is built once and that program is run for each case; the last case starts it with `v`,
// as the PR check does.
import os

const repo_root = os.real_path(os.join_path(@DIR, '..', '..')).replace('\\', '/')
const script = repo_root + '/hooks/check_scripts.vsh'
const two_hooks = ['hooks/check_powershell_parse.ps1', 'hooks/check_ps1_file_parse.ps1']

struct Out {
	code int
	out  string
	err  string
}

struct T {
mut:
	work  string
	check string
	n     int
	fails int
}

// start runs `exe` with `args` in the current folder and returns its exit code, stdout and stderr.
// What the check prints fits in a pipe, so the two are read one after the other.
fn start(exe string, args []string) Out {
	mut p := os.new_process(exe)
	p.set_args(args)
	p.set_redirect_stdio()
	p.run()
	out := p.stdout_slurp()
	err := p.stderr_slurp()
	p.wait()
	code := p.code
	p.close()
	return Out{code, out, err}
}

// g runs git in the current folder, or stops the run when git fails.
fn g(args []string) {
	mut all := ['git']
	all << args
	res := os.exec(all)
	if res.exit_code != 0 {
		eprintln('git ${args.join(' ')} failed in ${os.getwd()}: ${res.output}')
		exit(2)
	}
}

// put writes `path` under the current folder.
fn put(path string) {
	os.mkdir_all(os.dir(path)) or { panic(err) }
	os.write_file(path, 'text of ${path}\n') or { panic(err) }
}

// commit commits all that is in the current folder.
fn commit() {
	g(['add', '-A'])
	g(['-c', 'user.name=c', '-c', 'user.email=c@x', '-c', 'commit.gpgsign=false', 'commit', '-q',
		'-m', 'c'])
}

// repo makes a repository whose one commit holds `files` and makes it the current folder.
fn (t &T) repo(name string, files []string) {
	folder := t.work + '/' + name
	os.mkdir_all(folder) or { panic(err) }
	os.chdir(folder) or { panic(err) }
	g(['init', '-q', '-b', 'main', '.'])
	for file in files {
		put(file)
	}
	commit()
}

// named returns what the check prints for `files`.
fn named(files []string) string {
	return files.map('check_scripts: ${it}: a script here is a V script, name.vsh (AGENTS.md)\n').join('')
}

fn (mut t T) check(name string, o Out, code int, out string, err string) {
	t.n++
	if o.code == code && o.out == out && o.err == err {
		println('  ok: ${name}')
	} else {
		println('  FAIL: ${name}: exit ${o.code}, expected ${code}; printed: ${o.out}; on stderr: ${o.err}')
		t.fails++
	}
}

// expect runs the check on the current folder, which must name `files` and nothing else.
fn (mut t T) expect(name string, files []string) {
	t.check(name, start(t.check, ['.']), if files.len > 0 { 1 } else { 0 }, named(files), '')
}

mut t := T{}
t.work = os.join_path(os.vtmp_dir(), 'check_scripts_test_${os.getpid()}').replace('\\', '/')
os.rmdir_all(t.work) or {}
os.mkdir_all(t.work) or { panic(err) }
// No setting of this machine or account reaches the scratch repositories.
os.write_file(t.work + '/no_config', '') or { panic(err) }
os.setenv('GIT_CONFIG_GLOBAL', t.work + '/no_config', true)
os.setenv('GIT_CONFIG_SYSTEM', t.work + '/no_config', true)
os.unsetenv('GIT_DIR')
os.unsetenv('GIT_WORK_TREE')
t.check = t.work + '/check_scripts.exe'
built := os.exec([@VEXE, '-skip-running', '-o', t.check, script])
if built.exit_code != 0 {
	eprintln('cannot build ${script}: ${built.output}')
	exit(2)
}

println('controls')
t.repo('v_script', ['run.vsh', 'README.md'])
t.expect('v_script', [])
t.repo('shell_script', ['run.sh', 'README.md'])
t.expect('shell_script', ['run.sh'])
if t.fails > 0 {
	println('a control failed; no other case means anything')
	exit(1)
}

println('names')
t.repo('powershell', ['a/run.ps1'])
t.expect('powershell', ['a/run.ps1'])
t.repo('batch', ['run.bat'])
t.expect('batch', ['run.bat'])
t.repo('python', ['reference/probes/rev1/designs/mk.py'])
t.expect('python_in_a_probe_folder', ['reference/probes/rev1/designs/mk.py'])
t.repo('capitals', ['RUN.Sh'])
t.expect('capitals', ['RUN.Sh'])
t.repo('several', ['a.sh', 'b.vsh', 'c.py'])
t.expect('every_one_is_named', ['a.sh', 'c.py'])
t.repo('a_space', ['two words.sh', 'é.sh'])
t.expect('names_git_would_quote', ['two words.sh', 'é.sh'])
t.repo('near_misses', ['run.sh.txt', 'sh', 'push', 'bat/x.md', 'x.awk', 'x.js'])
t.expect('names_that_only_look_like_one', [])

println('the two hooks that stay PowerShell')
t.repo('two_hooks', two_hooks)
t.expect('two_hooks', [])
t.repo('third_hook', ['hooks/check_another.ps1'])
t.expect('a_third_hook', ['hooks/check_another.ps1'])
t.repo('moved_hook', ['old/hooks/check_powershell_parse.ps1'])
t.expect('a_hook_of_that_name_elsewhere', ['old/hooks/check_powershell_parse.ps1'])

println('what is read')
t.repo('not_committed', ['README.md'])
put('run.sh')
t.expect('a_file_not_committed_is_passed_over', [])
t.repo('removed', ['run.sh', 'README.md'])
g(['rm', '-q', 'run.sh'])
commit()
t.expect('a_script_the_last_commit_removed', [])
t.repo('inside', ['run.sh', 'docs/a.md'])
os.chdir('docs') or { panic(err) }
t.expect('the_whole_repository_from_a_folder_in_it', ['run.sh'])

println('what cannot be read, and the arguments')
os.mkdir_all(t.work + '/plain') or { panic(err) }
os.chdir(t.work + '/plain') or { panic(err) }
os.setenv('GIT_CEILING_DIRECTORIES', t.work, true)
plain := start(t.check, ['.'])
t.check('a_folder_that_is_no_repository', Out{plain.code, plain.out.all_before('fatal'), plain.err},
	1, 'check_scripts: cannot list the files of .: ', '')
os.unsetenv('GIT_CEILING_DIRECTORIES')
usage := 'check_scripts: usage: check_scripts.vsh <checkout>\n'
t.check('no_argument', start(t.check, []), 1, '', usage)
t.check('an_empty_argument', start(t.check, ['']), 1, '', usage)
t.check('two_arguments', start(t.check, ['.', 'x']), 1, '', usage)
path := os.getenv('PATH')
os.setenv('PATH', t.work + '/plain', true)
no_git := start(t.check, [t.work + '/v_script'])
os.setenv('PATH', path, true)
t.check('no_git_on_path', no_git, 1, 'check_scripts: git is not on PATH\n', '')

println('started with v, as the PR check starts it')
os.chdir(t.work + '/shell_script') or { panic(err) }
t.check('v_names_a_shell_script', start(@VEXE, [script, '.']), 1, named(['run.sh']), '')

os.chdir(repo_root) or { panic(err) }
os.rmdir_all(t.work) or {}
println('=== check_scripts: ${t.n - t.fails} passed, ${t.fails} failed ===')
if t.fails > 0 {
	exit(1)
}
