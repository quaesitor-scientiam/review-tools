#!/usr/bin/env -S v

// Cases for hooks/check_pr_rev.vsh, each on a scratch repository: a `main` whose page is at rev 7,
// and one commit on a branch. Every case checks the exit code, a text only its own outcome prints
// on stdout, and that stderr is empty unless the case says otherwise.
//
// Usage: v tests/check_pr_rev/run.vsh      (from anywhere; exits 1 when a case fails)
//
// The check is built once and that program is run for each case, from inside the scratch
// repository with `.` as the checkout; the last cases start it with `v`, as the PR check does.
import os
import time

const limit = 60 * time.second
const repo_root = os.real_path(os.join_path(@DIR, '..', '..')).replace('\\', '/')
const script = repo_root + '/hooks/check_pr_rev.vsh'
const html = 'reference/code-review-reference.html'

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

// stderr_of reads the stderr of `p` to its end.
fn stderr_of(mut p os.Process) string {
	return p.stderr_slurp()
}

// stdout_of reads the stdout of `p` to its end.
fn stdout_of(mut p os.Process) string {
	return p.stdout_slurp()
}

// start runs `cmd` with `args` in the current folder and returns its exit code, stdout and
// stderr, the two read at once. A program still running after `limit` is ended, and its exit
// code is then -2: a check that waits for ever is a failed case, not a run that never ends.
fn start(cmd string, args []string) Out {
	exe := if os.is_abs_path(cmd) {
		cmd
	} else {
		os.find_abs_path_of_executable(cmd) or {
			eprintln('${cmd} is not on PATH')
			exit(2)
		}
	}
	mut p := os.new_process(exe)
	p.set_args(args)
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
	return Out{code, out, errs}
}

// g runs git in the current folder, or stops the run when git fails.
fn g(args []string) {
	o := start('git', args)
	if o.code != 0 {
		eprintln('git ${args.join(' ')} failed in ${os.getwd()}: ${o.out}${o.err}')
		exit(2)
	}
}

fn put(path string, text string) {
	os.mkdir_all(os.dir(path)) or { panic(err) }
	os.write_file(path, text) or { panic(err) }
}

// page writes a page whose subtitle names `rev`.
fn page(rev string) {
	put(html, '<p>Generated 2026-01-01, rev ${rev} (see Changelog)</p>\n')
}

fn commit(msg string) {
	g(['add', '-A'])
	g(['-c', 'user.name=c', '-c', 'user.email=c@x', '-c', 'commit.gpgsign=false', 'commit', '-q',
		'-m', msg])
}

// repo makes a fresh repository on branch `pr`, cut from a `main` whose page is at `base_rev`,
// and makes it the current folder.
fn (t &T) repo(name string, base_rev string) {
	folder := t.work + '/' + name
	os.mkdir_all(folder) or { panic(err) }
	os.chdir(folder) or { panic(err) }
	g(['init', '-q', '-b', 'main', '.'])
	page(base_rev)
	put('skills/vreview/SKILL.md', 'rules\n')
	put('README.md', 'doc\n')
	commit('base')
	g(['checkout', '-q', '-b', 'pr'])
}

// add appends a line to `path`.
fn add(path string, line string) {
	old := os.read_file(path) or { '' }
	put(path, old + line + '\n')
}

fn (mut t T) check(name string, ok bool, detail string) {
	t.n++
	if ok {
		println('  ok: ${name}')
	} else {
		println('  FAIL: ${name}: ${detail}')
		t.fails++
	}
}

// expect runs the check on the current folder against `base` with `title`. It must exit `code`,
// print `text` on stdout (nothing at all when `text` is empty) and nothing on stderr.
fn (mut t T) expect(name string, code int, text string, title string, base string) {
	o := start(t.check, ['.', base, title])
	ok := o.code == code && (text != '' || o.out == '') && o.out.contains(text) && o.err == ''
	t.check(name, ok, "exit ${o.code}, expected ${code} and '${text}'; printed: ${o.out}; on stderr: ${o.err}")
}

mut t := T{}
t.work = os.join_path(os.vtmp_dir(), 'check_pr_rev_test_${os.getpid()}').replace('\\', '/')
os.rmdir_all(t.work) or {}
os.mkdir_all(t.work) or { panic(err) }
// No setting of this machine or account reaches the scratch repositories.
put(t.work + '/no_config', '')
os.setenv('GIT_CONFIG_GLOBAL', t.work + '/no_config', true)
os.setenv('GIT_CONFIG_SYSTEM', t.work + '/no_config', true)
os.unsetenv('GIT_DIR')
os.unsetenv('GIT_WORK_TREE')
t.check = t.work + '/check_pr_rev.exe'
built := os.exec([@VEXE, '-skip-running', '-o', t.check, script])
if built.exit_code != 0 {
	eprintln('cannot build ${script}: ${built.output}')
	exit(2)
}
skill := 'skills/vreview/SKILL.md'

println('controls')
t.repo('docs_only', '7')
add('README.md', 'more')
commit('c')
t.expect('docs_only', 0, '', 'docs: a line', 'main')
t.repo('skipped_rev', '7')
page('9')
commit('c')
t.expect('skipped_rev', 1, 'check_pr_rev: the page says rev 9; main is at rev 7, so this PR is rev 8\n',
	'vreview: rev 9 - a rule', 'main')
if t.fails > 0 {
	println('a control failed; no other case means anything')
	exit(1)
}

println('one rev above')
t.repo('next_rev', '7')
page('8')
add(skill, 'r8')
commit('c')
t.expect('next_rev', 0, '', 'vreview: rev 8 - a rule', 'main')
t.expect('next_rev_other_title', 1, "check_pr_rev: the title of this PR must start with 'vreview: rev 8 - '\n",
	'rev 8: a rule', 'main')
t.expect('next_rev_title_of_another_rev', 1, "must start with 'vreview: rev 8 - '", 'vreview: rev 80 - a rule',
	'main')
t.expect('next_rev_title_not_at_the_start', 1, "must start with 'vreview: rev 8 - '",
	'Revert vreview: rev 8 - a rule', 'main')
t.expect('next_rev_title_without_the_dash', 1, "must start with 'vreview: rev 8 - '",
	'vreview: rev 8', 'main')

println('another distance')
t.repo('lower_rev', '7')
page('6')
commit('c')
t.expect('lower_rev', 1, 'page says rev 6; main is at rev 7, so this PR is rev 8', 'vreview: rev 6 - a rule',
	'main')
t.repo('two_above', '7')
page('9')
commit('c')
t.expect('two_above_with_a_docs_title', 1, 'page says rev 9; main is at rev 7, so this PR is rev 8',
	'docs: a line', 'main')

println('the same rev')
// Two PRs took rev 8 and the other one merged: main is at 8 and this branch, not rebased, at 8 too.
t.repo('taken_rev', '7')
page('8')
add(skill, 'mine')
commit('c')
g(['checkout', '-q', 'main'])
page('8')
add('README.md', 'theirs')
commit('other')
g(['checkout', '-q', 'pr'])
t.expect('taken_rev', 1, 'check_pr_rev: the title names a rev, but rev 8 is taken: renumber this PR to rev 9 (page, rule text and title)\n',
	'vreview: rev 8 - mine', 'main')
t.repo('skill_same_rev', '7')
add(skill, 'typo')
commit('c')
t.expect('skill_same_rev', 0, '::notice::skills/vreview/SKILL.md changed and the page stays at rev 7. A new or changed rule needs rev 8; a wording fix does not.\n',
	'vreview: reword a line', 'main')
t.expect('same_rev_title_without_a_number', 0, '::notice::', 'vreview: rev numbers explained',
	'main')
t.expect('same_rev_title_quotes_a_rev', 0, '::notice::', 'docs: what vreview: rev 7 - says',
	'main')
t.expect('same_rev_title_ends_where_the_number_would_be', 0, '::notice::', 'vreview: rev ',
	'main')
// A digit where the rev of a `vreview: rev N` title would stand, in a title of another kind.
t.expect('same_rev_title_of_another_kind_with_a_digit_there', 0, '::notice::', 'docs: a line 7 of it',
	'main')
t.expect('same_rev_title_names_any_rev', 1, 'rev 7 is taken', 'vreview: rev 3', 'main')
t.repo('two_skills', '7')
add(skill, 'typo')
put('skills/other/SKILL.md', 'new\n')
put('skills/deep/er/SKILL.md', 'new\n')
commit('c')
t.expect('every_changed_skill_file_is_named', 0, '::notice::skills/deep/er/SKILL.md skills/other/SKILL.md skills/vreview/SKILL.md changed and',
	'docs: a line', 'main')
t.repo('other_skill_file', '7')
put('skills/vreview/notes.md', 'x\n')
put('SKILL.md', 'x\n')
put('docs/SKILL.md', 'x\n')
commit('c')
t.expect('other_skill_file_is_no_rule', 0, '', 'docs: notes', 'main')
// main changed a SKILL.md after this branch was cut: not this PR's change.
t.repo('main_moved', '7')
add('README.md', 'more')
commit('c')
g(['checkout', '-q', 'main'])
add(skill, 'theirs')
commit('other')
g(['checkout', '-q', 'pr'])
t.expect('skill_changed_on_main_only', 0, '', 'docs: a line', 'main')

println('the page')
t.repo('no_rev_on_page', '7')
put(html, '<p>none</p>\n')
commit('c')
t.expect('no_rev_on_page', 1, 'check_pr_rev: no rev in the page of this PR\n', 'docs: a line',
	'main')
t.repo('no_rev_on_base', '7')
g(['checkout', '-q', 'main'])
put(html, '<p>none</p>\n')
commit('other')
g(['checkout', '-q', 'pr'])
t.expect('no_rev_on_the_page_of_the_base', 1, 'check_pr_rev: no rev in the page of main\n',
	'docs: a line', 'main')
t.repo('two_numbers', '7')
put(html, '<p>Generated 2026-01-01, rev 8</p>\n<p>Generated 2025-01-01, rev 3</p>\n')
commit('c')
t.expect('first_rev_on_the_page_counts', 0, '', 'vreview: rev 8 - a rule', 'main')
t.repo('near_misses', '7')
put(html, 'Generated , rev 5\nGenerated 2026-01-01, rev x\nGenerated 2026-01-01; rev 4\nGenerated Generated 2026-01-01, rev 8')
commit('c')
t.expect('lines_that_only_look_like_the_subtitle_are_passed_over', 0, '', 'vreview: rev 8 - a rule',
	'main')
// A page larger than a pipe holds, as the real one is: git's output is read while git writes it.
t.repo('large_page', '7')
put(html, '<p>Generated 2026-01-01, rev 8</p>\n' + '<p>a line of the page</p>\n'.repeat(20000))
commit('c')
t.expect('a_large_page', 0, '', 'vreview: rev 8 - a rule', 'main')
t.repo('dash_after', '7')
put(html, 'Generated 2026-01-01, rev 8-1 and on\n')
commit('c')
t.expect('a_rev_ends_at_a_dash', 0, '', 'vreview: rev 8 - a rule', 'main')
t.repo('cut_short', '7')
put(html, 'Generated 2026-01-01, rev 7\nGenerated 2026-01-01, rev ')
commit('c')
t.expect('a_page_that_ends_inside_the_subtitle', 0, '', 'docs: a line', 'main')
t.repo('cut_shorter', '7')
put(html, 'Generated 2026-01-01, rev \nGenerated ')
commit('c')
t.expect('a_page_that_ends_after_the_first_word', 1, 'no rev in the page of this PR',
	'docs: a line', 'main')
t.repo('no_base', '7')
t.expect('unknown_base', 1, 'check_pr_rev: no rev in the page of no-such-ref\n', 'docs: a line',
	'no-such-ref')

println('a rev with a zero in front, or too long')
t.repo('zero_same', '08')
add('README.md', 'more')
commit('c')
t.expect('zero_same_rev_docs', 0, '', 'docs: a line', 'main')
t.expect('zero_same_rev_title_names_a_rev', 1, 'rev 08 is taken: renumber this PR to rev 9 ',
	'vreview: rev 8 - x', 'main')
t.repo('zero_next', '08')
page('09')
commit('c')
t.expect('zero_next_rev', 0, '', 'vreview: rev 09 - x', 'main')
t.repo('zero_head', '7')
page('08')
commit('c')
t.expect('zero_head_title_as_the_page_writes_it', 0, '', 'vreview: rev 08 - x', 'main')
t.expect('zero_head_title_written_another_way', 1, "must start with 'vreview: rev 08 - '",
	'vreview: rev 8 - x', 'main')
t.repo('zero_ten', '7')
page('010')
commit('c')
t.expect('zero_is_not_octal', 1, 'page says rev 010; main is at rev 7, so this PR is rev 8',
	'vreview: rev 010 - x', 'main')
t.repo('long_head', '7')
page('1234567890')
commit('c')
t.expect('a_rev_of_ten_digits_is_refused', 1, 'check_pr_rev: the page of this PR says rev 1234567890, which is too long to be a rev\n',
	'docs: a line', 'main')
t.repo('nine_digits', '999999998')
page('999999999')
commit('c')
t.expect('a_rev_of_nine_digits_is_a_rev', 0, '', 'vreview: rev 999999999 - x', 'main')
t.repo('long_base', '99999999999999999999')
page('8')
commit('c')
t.expect('a_base_rev_of_twenty_digits_is_refused', 1, 'check_pr_rev: the page of main says rev 99999999999999999999, which is too long to be a rev\n',
	'docs: a line', 'main')

println('what cannot be compared, and the arguments')
// A base that shares no commit with this branch: the pages can be read, the change cannot.
t.repo('no_common_commit', '7')
add(skill, 'typo')
commit('c')
g(['checkout', '-q', '--orphan', 'apart'])
commit('apart')
g(['checkout', '-q', 'pr'])
apart := start(t.check, ['.', 'apart', 'docs: a line'])
t.check('no_common_commit', apart.code == 1 && apart.out == 'check_pr_rev: cannot compare with apart\n'
	&& apart.err.contains('apart...HEAD'), 'exit ${apart.code}; printed: ${apart.out}; on stderr: ${apart.err}')
os.chdir(t.work) or { panic(err) }
os.mkdir_all(t.work + '/plain') or { panic(err) }
os.chdir(t.work + '/plain') or { panic(err) }
t.expect('a_folder_that_is_no_repository', 1, 'check_pr_rev: no rev in the page of this PR\n',
	'docs: a line', 'main')
os.chdir(t.work + '/docs_only') or { panic(err) }
for name, args in {
	'no_arguments':    []string{}
	'no_title':        ['.', 'main']
	'an_empty_title':  ['.', 'main', '']
	'an_empty_base':   ['.', '', 'docs: a line']
	'an_empty_folder': ['', 'main', 'docs: a line']
} {
	u := start(t.check, args)
	t.check(name, u.code == 1 && u.out == ''
		&& u.err == 'check_pr_rev: usage: check_pr_rev.vsh <checkout> <base-ref> <PR title>\n',
		'exit ${u.code}; printed: ${u.out}; on stderr: ${u.err}')
}
extra := start(t.check, ['.', 'main', 'docs: a line', 'more'])
t.check('a_fourth_argument_is_passed_over', extra.code == 0 && extra.out == '', 'exit ${extra.code}: ${extra.out}${extra.err}')
// The checkout given by its full path, from another folder.
os.chdir(t.work) or { panic(err) }
far := start(t.check, [t.work + '/skipped_rev', 'main', 'vreview: rev 9 - a rule'])
t.check('the_checkout_by_its_full_path', far.code == 1 && far.out.contains('page says rev 9'),
	'exit ${far.code}: ${far.out}${far.err}')

// With no git to start, the check says so; it does not report a page with no rev.
os.chdir(t.work + '/docs_only') or { panic(err) }
path := os.getenv('PATH')
os.setenv('PATH', t.work + '/plain', true)
no_git := start(t.check, ['.', 'main', 'docs: a line'])
os.setenv('PATH', path, true)
t.check('no_git_on_path', no_git.code == 1 && no_git.out == 'check_pr_rev: git is not on PATH\n',
	'exit ${no_git.code}; printed: ${no_git.out}; on stderr: ${no_git.err}')

println('started with v, as the PR check starts it')
os.chdir(t.work + '/skipped_rev') or { panic(err) }
v1 := start(@VEXE, [script, '.', 'main', 'vreview: rev 9 - a rule'])
t.check('v_refuses_a_skipped_rev', v1.code == 1 && v1.out.contains('page says rev 9; main is at rev 7'),
	'exit ${v1.code}: ${v1.out}${v1.err}')
os.chdir(t.work + '/skill_same_rev') or { panic(err) }
v2 := start(@VEXE, [script, '.', 'main', '-o: a title that starts like an option'])
t.check('v_passes_a_title_that_starts_with_a_dash', v2.code == 0 && v2.out.starts_with('::notice::skills/vreview/SKILL.md changed'),
	'exit ${v2.code}: ${v2.out}${v2.err}')

os.chdir(repo_root) or { panic(err) }
os.rmdir_all(t.work) or {}
println('=== check_pr_rev: ${t.n - t.fails} passed, ${t.fails} failed ===')
if t.fails > 0 {
	exit(1)
}
