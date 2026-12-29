#!/usr/bin/env -S v

// Cases for hooks/check_reference.vsh, each on a scratch repository that starts in step: a page
// at rev 7 with its changelog entry and one item, one skill that names rev 7, and a corpus of one
// row in both copies. Every case changes one thing and checks the exit code and the whole of
// stdout; stderr must be empty unless the case says otherwise.
//
// Usage: v tests/check_reference/run.vsh      (from anywhere; exits 1 when a case fails)
//
// The check is built once and that program is run for each case; the last case starts it with
// `v`, as the PR check does. The cases of what node finds run when node is on PATH, and the case
// of a machine with no node is left out on Windows; each prints what it left out.
import os
import time

const limit = 60 * time.second
const repo_root = os.real_path(os.join_path(@DIR, '..', '..')).replace('\\', '/')
const script = repo_root + '/hooks/check_reference.vsh'
const html = 'reference/code-review-reference.html'
const md = 'reference/code-review-misses.md'
const js = 'reference/code-review-misses-data.js'
const skill = 'skills/a/SKILL.md'
const is_windows = os.user_os() == 'windows'
const md_head = '# Misses\n\n| Class | Angle | What was missed | Detector / check |\n|---|---|---|---|\n'
const md_row = '| a class | A | something missed | a detector |\n'
const js_head = 'const MISS_ROWS = [\n'
const js_row = '"<tr><td>a class</td><td>A</td><td>something missed</td><td>a detector</td></tr>",\n'
const js_tail = '];\n'
const need = ' (need 4: Class | Angle | What was missed | Detector / check; escape a pipe in code as \\|)'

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

// add appends `text` to `path`.
fn add(path string, text string) {
	put(path, (os.read_file(path) or { '' }) + text)
}

// page_of returns a page at `rev`: its subtitle, its changelog entry and one item marked with it.
fn page_of(rev string) string {
	return '<p>Generated 2026-01-01, rev ${rev} (see Changelog)</p>\n<div class="changelog-body"><strong>rev ${rev}</strong> a change</div>\n<ul><li>an item (rev ${rev})</li></ul>\n'
}

fn commit(msg string) {
	g(['add', '-A'])
	g(['-c', 'user.name=c', '-c', 'user.email=c@x', '-c', 'commit.gpgsign=false', 'commit', '-q',
		'-m', msg])
}

// repo makes a fresh repository that is in step at rev 7, on branch `pr` cut from `main`, and
// makes it the current folder. `pr` has no upstream.
fn (t &T) repo(name string) {
	folder := t.work + '/' + name
	os.mkdir_all(folder) or { panic(err) }
	os.chdir(folder) or { panic(err) }
	g(['init', '-q', '-b', 'main', '.'])
	put(html, page_of('7'))
	put(skill, 'a rule (rev 7)\n')
	put(md, md_head + md_row)
	put(js, js_head + js_row + js_tail)
	commit('base')
	g(['checkout', '-q', '-b', 'pr'])
}

// cloned makes a repository as repo does, with `extra` appended to its skill on `main` when it
// is not '', and a clone of it, which it makes the current folder. In the clone `origin` is the
// first repository, with `main` on record as its default branch, and the branch `pr` is cut from
// `origin/main` with no upstream. It returns the folder of the first repository.
fn (t &T) cloned(name string, extra string) string {
	t.repo(name)
	g(['checkout', '-q', 'main'])
	if extra != '' {
		add(skill, extra)
		commit('extra')
	}
	first := t.work + '/' + name
	g(['clone', '-q', '-c', 'core.autocrlf=false', first, first + '_clone'])
	os.chdir(first + '_clone') or { panic(err) }
	g(['checkout', '-q', '--no-track', '-b', 'pr', 'origin/main'])
	return first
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

// expect runs the check on the current folder, with `rev` when it is not '-'. It must exit 0 and
// print nothing when `lines` is empty, else exit 1 and print exactly `lines`, each after `- `;
// and nothing on stderr.
fn (mut t T) expect(name string, rev string, lines []string) {
	o := start(t.check, if rev == '-' { ['.'] } else { ['.', rev] })
	want := if lines.len == 0 { '' } else { lines.map('- ' + it).join('\n') + '\n' }
	code := if lines.len == 0 { 0 } else { 1 }
	t.check(name, o.code == code && o.out == want && o.err == '', 'exit ${o.code}, expected ${code}; printed: ${o.out}expected: ${want}on stderr: ${o.err}')
}

// failed runs the check on the current folder. It must exit 1, print nothing on stderr, and print
// one line for each pair of `lines`, in order, that holds both texts of the pair.
fn (mut t T) failed(name string, lines [][]string) {
	o := start(t.check, ['.'])
	said := o.out.trim_right('\n').split('\n')
	mut ok := o.code == 1 && o.err == '' && said.len == lines.len
	for i, want in lines {
		ok = ok && said[i].contains(want[0]) && said[i].contains(want[1])
	}
	t.check(name, ok, 'exit ${o.code}; printed: ${o.out}; on stderr: ${o.err}')
}

// stand sets what the stand-in answers to the call that holds `call`.
fn stand(call string, code string, out string, said string) {
	os.setenv('STAND_CALL', call, true)
	os.setenv('STAND_CODE', code, true)
	os.setenv('STAND_OUT', out, true)
	os.setenv('STAND_ERR', said, true)
}

// drop_object removes the loose object that `rev` names in the current folder's repository.
fn drop_object(rev string) {
	id := start('git', ['rev-parse', rev]).out.trim_space()
	path := '.git/objects/${id[..2]}/${id[2..]}'
	os.chmod(path, 0o644) or { panic(err) }
	os.rm(path) or { panic(err) }
}

// below, no_entry and no_item return the three lines of a page that is not at `rev`.
fn below(have string, rev string) string {
	return "page subtitle says rev ${have}; this change is rev ${rev} (set 'Generated DATE, rev ${rev}')"
}

fn no_entry(rev string) string {
	return 'no changelog entry \'<div class="changelog-body"><strong>rev ${rev}</strong>\' (insert it before the previous rev\'s entry)'
}

fn no_item(rev string) string {
	return "no page item marked '(rev ${rev})': an angle card check-item and angleData panel entry per new bullet, or a Phase R <li> for a process rule"
}

// long_line returns the line printed for an added skill line of `n` characters at `where`.
fn long_line(where string, n int, start string) string {
	return '${where} is ${n} characters, over the 100 an added line of a skill may have: ${start}'
}

mut t := T{}
t.work = os.join_path(os.vtmp_dir(), 'check_reference_test_${os.getpid()}').replace('\\', '/')
os.rmdir_all(t.work) or {}
os.mkdir_all(t.work) or { panic(err) }
// No setting of this machine or account reaches the scratch repositories.
// Git's automatic maintenance would pack the loose objects that some cases remove.
put(t.work + '/no_config', '[maintenance]\n\tauto = false\n[gc]\n\tauto = 0\n')
os.setenv('GIT_CONFIG_GLOBAL', t.work + '/no_config', true)
os.setenv('GIT_CONFIG_SYSTEM', t.work + '/no_config', true)
os.unsetenv('GIT_DIR')
os.unsetenv('GIT_WORK_TREE')
// No GIT_TRACE variable of the caller reaches git: one of 0 would silence a configured trace.
for name in os.environ().keys() {
	if name.to_upper_ascii().starts_with('GIT_TRACE') {
		os.unsetenv(name)
	}
}
t.check = t.work + '/check_reference.exe'
built := os.exec([@VEXE, '-skip-running', '-o', t.check, script])
if built.exit_code != 0 {
	eprintln('cannot build ${script}: ${built.output}')
	exit(2)
}
has_node := os.exists_in_system_path('node')

println('controls')
t.repo('in_step')
t.expect('in_step', '-', [])
t.repo('page_below')
put(skill, 'a rule (rev 8)\n')
t.expect('page_below', '-', [below('7', '8'), no_entry('8'), no_item('8')])
if t.fails > 0 {
	println('a control failed; no other case means anything')
	exit(1)
}

println('which rev the page must be at')
t.repo('rev_given')
t.expect('the_rev_given_when_it_is_above_the_skills', '8', [below('7', '8'), no_entry('8'),
	no_item('8')])
t.expect('the_skills_rev_when_the_rev_given_is_below', '6', [])
t.expect('an_empty_rev_is_no_rev', '', [])
t.repo('several_skills')
put('skills/b/SKILL.md', 'older (rev 3), newer (rev 10), and rev 9\n')
put('skills/c/SKILL.md', 'prev 2\n')
t.expect('the_highest_rev_any_skill_names_as_a_number', '-', [below('7', '10'), no_entry('10'),
	no_item('10')])
t.repo('skill_places')
put('skills/SKILL.md', 'rev 20\n')
put('skills/a/deep/SKILL.md', 'rev 21\n')
put('skills/a/notes.md', 'rev 22\n')
put('skills/.hidden/SKILL.md', 'rev 23\n')
put('docs/SKILL.md', 'rev 24\n')
t.expect('only_a_skill_file_of_a_folder_of_skills_counts', '-', [])
t.repo('no_rev_anywhere')
put(skill, 'a rule\n')
put(html, '<p>a page with no subtitle</p>\n')
t.expect('no_rev_named_and_none_given_checks_no_rev', '-', [])
t.expect('rev_0_given_with_no_skill_rev_is_a_rev', '0', [
	"page subtitle has no 'Generated DATE, rev N'",
	no_entry('0'),
	no_item('0'),
])
t.expect('a_rev_given_with_no_skill_rev', '8', [
	"page subtitle has no 'Generated DATE, rev N'",
	no_entry('8'),
	no_item('8'),
])
t.repo('no_skills')
os.rmdir_all('skills') or { panic(err) }
t.expect('no_skills_folder', '-', [])
t.expect('no_skills_folder_and_a_rev', '7', [])

println('the page')
t.repo('page_above')
put(html, page_of('7').replace('Generated 2026-01-01, rev 7', 'Generated 2026-01-01, rev 9'))
t.expect('a_page_above_the_rev_is_in_step', '-', [])
t.repo('no_entry')
put(html, page_of('7').replace('<strong>rev 7</strong>', '<strong>rev 70</strong>'))
t.expect('no_changelog_entry', '-', [no_entry('7')])
t.repo('no_item')
put(html, page_of('7').replace('(rev 7)</li>', '(rev 70)</li>'))
t.expect('no_item', '-', [no_item('7')])
for i, end in ['</strong>', '</div>', '</li>', '.', "'"] {
	t.repo('item_end_${i}')
	// The page keeps as many <div> as </div>, which node counts.
	opener := if end == '</div>' { '<div>' } else { '' }
	put(html, page_of('7').replace('(rev 7)</li>', '${opener}(rev 7)${end}</li>'))
	t.expect('an_item_may_end_with_${i}', '-', [])
}
t.repo('item_other_end')
put(html, page_of('7').replace('(rev 7)</li>', '(rev 7) and more</li>'))
t.expect('an_item_followed_by_other_text_is_none', '-', [no_item('7')])
t.repo('skill_rev_0')
put(skill, 'a rule (rev 0)\n')
t.expect('rev_0_named_by_a_skill_is_a_rev', '-', [no_entry('0'), no_item('0')])
t.repo('skill_ends_in_rev')
put(skill, 'a rule, rev 8')
put('skills/b/SKILL.md', 'and this one ends in rev ')
put('skills/c/notes.md', 'a folder of skills with no skill file\n')
t.expect('a_skill_that_ends_inside_its_rev', '-', [below('7', '8'), no_entry('8'), no_item('8')])
// Lines that only look like the subtitle, each with a lower rev, stand before it.
t.repo('near_misses')
put(html, 'Generated , rev 3\nGenerated 2026-01-01; rev 4\nGenerated 2026-01-01, rev x\n' + page_of('7'))
t.expect('lines_that_only_look_like_the_subtitle_are_passed_over', '-', [])
t.repo('dash_after')
put(html, page_of('7').replace('rev 7 (see', 'rev 7-1234567890 (see'))
t.expect('a_rev_ends_at_a_dash', '-', [])
t.repo('page_ends_in_rev')
put(html, page_of('7').replace('<p>Generated 2026-01-01, rev 7 (see Changelog)</p>\n', '') +
	'Generated 2026-01-01, rev 7')
t.expect('a_page_that_ends_inside_its_subtitle', '-', [])
t.repo('first_subtitle')
put(html, page_of('7') + '<p>Generated 2020-01-01, rev 3</p>\n')
t.expect('the_first_subtitle_counts', '-', [])
t.repo('no_page')
os.rm(html) or { panic(err) }
put(skill, 'a rule (rev 8) and $1\n')
t.expect('no_page_is_nothing_to_check', '-', [])
t.expect('no_page_and_a_rev_that_is_no_number', 'abc', [])

println('odd revs')
t.repo('zero_given')
put(html, page_of('8'))
t.expect('a_rev_given_with_a_zero_in_front_is_looked_up_as_written', '08', [
	no_entry('08'),
	no_item('08'),
])
t.repo('zero_page')
put(html, page_of('08'))
t.expect('a_page_rev_with_a_zero_in_front_is_compared_as_a_number', '8', [
	no_entry('8'),
	no_item('8'),
])
t.repo('zero_skill')
put(html, page_of('10'))
put(skill, 'rev 010\n')
t.expect('a_skill_rev_with_a_zero_in_front', '-', [no_entry('010'), no_item('010')])
t.repo('two_spellings')
put(html, page_of('8'))
put(skill, 'rev 08 and rev 8\n')
t.expect('of_two_spellings_of_one_rev_the_one_without_the_zero', '-', [])
t.repo('two_spellings_other_order')
put(html, page_of('8'))
put(skill, 'rev 8 and rev 08\n')
t.expect('of_two_spellings_in_the_other_order_the_same_one', '-', [])
t.repo('odd_given')
for name, rev in {
	'letters':          'abc'
	'ten_digits':       '1234567890'
	'a_space_in_front': ' 8'
	'a_letter_after':   '8x'
	'a_minus':          '-8'
} {
	o := start(t.check, ['.', rev])
	t.check('a_rev_given_that_is_${name}', o.code == 1
		&& o.out == '- the rev given, "${rev}", is not a number of at most nine digits\n'
		&& o.err == '', 'exit ${o.code}; printed: ${o.out}; on stderr: ${o.err}')
}
t.expect('a_rev_given_of_nine_digits', '999999999', [below('7', '999999999'), no_entry('999999999'),
	no_item('999999999')])
t.repo('long_page')
put(html, page_of('12345678901'))
t.expect('a_page_rev_that_is_too_long', '-', [
	'page subtitle says rev 12345678901, which is too long to be a rev',
	no_entry('7'),
	no_item('7'),
])
t.repo('long_skill')
put('skills/b/SKILL.md', 'rev 12345678901\n')
t.expect('a_skill_rev_that_is_too_long', '-', ['skills/b/SKILL.md names rev 12345678901, which is too long to be a rev'])

println('a dollar sign and a digit in a skill')
t.repo('dollar')
put(skill, 'a rule (rev 7)\nfine: $ARGUMENTS and $ alone and 5$\nbad: ret $4 here\n')
put('skills/b/SKILL.md', 'costs $ 5 and $x1\n' + 'é'.repeat(70) + ' $1 ' + 'z'.repeat(20) +
	'\n9 lives, and no sign on this line\n')
t.expect('each_line_with_a_dollar_and_a_digit', '-', [
	'skills/a/SKILL.md:3 has a $ and a digit, which skill loading replaces with an argument; reword it: bad: ret $4 here',
	'skills/b/SKILL.md:2 has a $ and a digit, which skill loading replaces with an argument; reword it: ' +
		'é'.repeat(70) + ' $1 zzzzzz',
])

println('long lines added to a skill')
t.repo('long_added')
add(skill, 'x'.repeat(101) + '\n' + 'y'.repeat(100) + '\n' + 'é'.repeat(101) + '\n' +
	'é'.repeat(100) + '\n')
add(html, '<p>' + 'z'.repeat(150) + '</p>\n')
t.expect('an_added_line_over_100_characters_counted_as_characters', '-', [
	long_line('skills/a/SKILL.md:2', 101, 'x'.repeat(80)),
	long_line('skills/a/SKILL.md:4', 101, 'é'.repeat(80)),
])
t.repo('long_hunks')
put(skill, 'a rule (rev 7)\nl2\nl3\nl4\nl5\n')
commit('lines')
put(skill, 'a rule (rev 7)\nl2\n' + 'c'.repeat(101) + '\nl4\nl5\n' + 'd'.repeat(102) + '\n')
t.expect('the_line_number_in_each_hunk', '-', [
	long_line('skills/a/SKILL.md:3', 101, 'c'.repeat(80)),
	long_line('skills/a/SKILL.md:6', 102, 'd'.repeat(80)),
])
t.repo('long_on_base')
put(skill, 'a rule (rev 7)\n' + 'w'.repeat(120) + '\n')
commit('long')
add(skill, 'short\n')
t.expect('a_long_line_already_on_base_is_not_counted', '-', [])
put(skill, 'a rule (rev 7)\n' + 'v'.repeat(120) + '\nshort\n')
t.expect('a_long_line_that_is_edited_is_an_added_line', '-', [
	long_line('skills/a/SKILL.md:2', 120, 'v'.repeat(80)),
])
t.repo('long_places')
put('skills/b/SKILL.md', 'b\n')
put('skills/a/deep/SKILL.md', 'deep\n')
commit('more skills')
add('skills/b/SKILL.md', 'q'.repeat(101) + '\n')
add('skills/a/deep/SKILL.md', 'r'.repeat(101) + '\n')
add(skill, 'p'.repeat(101) + '\n')
t.expect('every_skill_file_and_only_skill_files', '-', [
	long_line('skills/a/SKILL.md:2', 101, 'p'.repeat(80)),
	long_line('skills/b/SKILL.md:2', 101, 'q'.repeat(80)),
])
t.repo('long_committed')
add(skill, 'k'.repeat(101) + '\n')
commit('c')
t.expect('a_committed_line_with_no_upstream_is_not_seen', '-', [])
g(['branch', '-q', '--set-upstream-to=main'])
t.expect('a_committed_line_is_compared_with_the_upstream', '-', [
	long_line('skills/a/SKILL.md:2', 101, 'k'.repeat(80)),
])
// An uncommitted edit to another file of the skills folder is no edit of a skill file.
put('skills/a/notes.md', 'notes\n')
commit('notes')
put('skills/a/notes.md', 'an edit\n')
t.expect('an_edit_to_another_file_under_skills_keeps_the_committed_lines', '-', [
	long_line('skills/a/SKILL.md:2', 101, 'k'.repeat(80)),
])
// The commits and the uncommitted change are one change: an edit of the skill file hides no
// committed line, staged or not, and its own long line is counted beside it.
add(skill, 'short\n')
t.expect('an_uncommitted_skill_edit_keeps_the_committed_lines', '-', [
	long_line('skills/a/SKILL.md:2', 101, 'k'.repeat(80)),
])
g(['add', '-A'])
t.expect('a_staged_skill_edit_keeps_the_committed_lines', '-', [
	long_line('skills/a/SKILL.md:2', 101, 'k'.repeat(80)),
])
add(skill, 'm'.repeat(102) + '\n')
t.expect('a_committed_and_an_uncommitted_line_are_both_counted', '-', [
	long_line('skills/a/SKILL.md:2', 101, 'k'.repeat(80)),
	long_line('skills/a/SKILL.md:4', 102, 'm'.repeat(80)),
])
put(skill, 'a rule (rev 7)\nthe k line, made short\n')
t.expect('a_committed_line_that_an_uncommitted_edit_shortens_is_gone', '-', [])
// With no upstream only the uncommitted change is seen, beside a commit or not.
t.repo('long_no_upstream')
add(skill, 'k'.repeat(101) + '\n')
commit('c')
add(skill, 'n'.repeat(103) + '\n')
t.expect('with_no_upstream_only_the_uncommitted_line_is_counted', '-', [
	long_line('skills/a/SKILL.md:3', 103, 'n'.repeat(80)),
])
// The change starts where the branch left its upstream, not at the upstream as it is now: a long
// line that both had, and that the upstream has shortened since, is no line of this change.
t.repo('long_main_moved')
g(['checkout', '-q', 'main'])
add(skill, 'w'.repeat(120) + '\n')
commit('long on main')
g(['checkout', '-q', '-B', 'pr', 'main'])
g(['branch', '-q', '--set-upstream-to=main'])
add(skill, 'mine\n')
commit('c')
g(['checkout', '-q', 'main'])
put(skill, 'a rule (rev 7)\nshortened on main\n')
commit('shortened')
g(['checkout', '-q', 'pr'])
t.expect('a_line_the_upstream_shortened_since_is_not_this_change', '-', [])
add(skill, 'not committed\n')
t.expect('nor_is_it_beside_an_uncommitted_edit', '-', [])
// With no upstream, in a clone, the change starts where the branch left the default branch of
// origin, which the clone has on record.
t.cloned('long_remote', '')
add(skill, 'k'.repeat(101) + '\n')
commit('c')
t.expect('with_no_upstream_a_committed_line_is_compared_with_the_default_branch_of_origin',
	'-', [
		long_line('skills/a/SKILL.md:2', 101, 'k'.repeat(80)),
	])
add(skill, 'm'.repeat(102) + '\n')
t.expect('and_an_uncommitted_line_beside_it_is_counted_too', '-', [
	long_line('skills/a/SKILL.md:2', 101, 'k'.repeat(80)),
	long_line('skills/a/SKILL.md:3', 102, 'm'.repeat(80)),
])
// Without that record the commits are not seen, whatever the branches of origin are called.
g(['checkout', '-q', '--', skill])
g(['remote', 'set-head', 'origin', '-d'])
t.expect('with_no_default_branch_on_record_a_committed_line_is_not_seen', '-', [])
// An upstream comes first: the long line of the branch this one is stacked on is not its own.
t.cloned('long_stacked', '')
g(['checkout', '-q', '--no-track', '-b', 'stack', 'origin/main'])
add(skill, 'k'.repeat(101) + '\n')
commit('stack')
g(['checkout', '-q', '-B', 'pr', 'stack'])
g(['branch', '-q', '--set-upstream-to=stack'])
add(skill, 'mine\n')
commit('c')
t.expect('an_upstream_comes_before_the_default_branch_of_origin', '-', [])
// As with an upstream, the change starts where the branch left origin, not at origin as it is.
moved := t.cloned('long_remote_moved', 'w'.repeat(120) + '\n')
add(skill, 'mine\n')
commit('c')
os.chdir(moved) or { panic(err) }
put(skill, 'a rule (rev 7)\nshortened on main\n')
commit('shortened')
os.chdir(moved + '_clone') or { panic(err) }
g(['fetch', '-q', 'origin'])
t.expect('a_line_origin_shortened_since_is_not_this_change', '-', [])
t.repo('long_lookalikes')
add(skill, '++ ' + 'h'.repeat(98) + '\n' + 'j'.repeat(101) + '\n' + 'w'.repeat(100) + '\r\n')
t.expect('an_added_line_that_starts_like_a_header_and_a_line_ending_in_cr', '-', [
	long_line('skills/a/SKILL.md:2', 101, '++ ' + 'h'.repeat(77)),
	long_line('skills/a/SKILL.md:3', 101, 'j'.repeat(80)),
])

println('the corpus, uncommitted')
t.repo('row_both')
add(md, '| b | B | missed | check |\n')
put(js, js_head + js_row + js_row + js_tail)
t.expect('a_row_in_both_copies', '-', [])
t.repo('row_md_only')
add(md, '| b | B | missed | check |\n')
t.expect('a_row_in_the_table_only', '-', ['corpus copies disagree: ${md} gains 1 row(s), ${js} gains 0 (a new row goes in both)'])
t.repo('row_js_only')
put(js, js_head + js_row + js_row + js_tail)
t.expect('a_row_in_the_data_only', '-', ['corpus copies disagree: ${md} gains 0 row(s), ${js} gains 1 (a new row goes in both)'])
t.repo('row_removed')
put(md, md_head)
t.expect('a_row_removed_from_the_table_only', '-', ['corpus copies disagree: ${md} gains -1 row(s), ${js} gains 0 (a new row goes in both)'])
t.repo('row_removed_both')
put(md, md_head)
put(js, js_head + js_tail)
t.expect('a_row_removed_from_both', '-', [])
t.repo('row_cells')
add(md, '| b | B | missed |\n| c | C | `a \\| b` | check |\n| d | D | a | b | c |\n|\n| \n| e |\n')
put(js, js_head + js_row.repeat(7) + js_tail)
t.expect('rows_that_are_not_four_cells', '-', [
	'${md} row has 3 cells: | b | B | missed |${need}',
	'${md} row has 5 cells: | d | D | a | b | c |${need}',
	'${md} row has 0 cells: | ${need}',
	'${md} row has 1 cells: | e |${need}',
	'corpus copies disagree: ${md} gains 5 row(s), ${js} gains 6 (a new row goes in both)',
])
t.repo('row_long')
add(md, '| ' + 'é'.repeat(100) + ' |\n')
put(js, js_head + js_row + js_row + js_tail)
t.expect('a_bad_row_is_shown_to_its_ninetieth_character', '-', [
	'${md} row has 1 cells: | ' + 'é'.repeat(88) + need,
])
t.repo('table_parts')
put(md, '# Misses\n\nMore words.\n\n| Class | Angle | What was missed | Detector / check |\n|---|---|---|---|\n' +
	md_row + '\n## Again\n\n| Class | Angle | What was missed | Detector / check |\n|---|---|---|---|\n')
t.expect('a_header_and_its_separator_are_no_rows', '-', [])
// A change larger than a pipe holds: git's output is read while git writes it.
t.repo('large_change')
add(md, '| b | B | missed | check |\n'.repeat(4000))
put(js, js_head + js_row.repeat(4001) + js_tail)
t.expect('a_large_change', '-', [])

println('the corpus, committed')
t.repo('unpushed')
add(md, '| b | B | missed | check |\n')
commit('c')
t.expect('no_upstream_compares_nothing', '-', [])
g(['branch', '-q', '--set-upstream-to=main'])
t.expect('unpushed_commits_are_compared_with_the_upstream', '-', ['corpus copies disagree: ${md} gains 1 row(s), ${js} gains 0 (a new row goes in both)'])
// An uncommitted change of either copy is compared together with the commits: the row the
// commit gave the table and the row the edit gives the data are one row in both.
put(js, js_head + js_row + js_row + js_tail)
t.expect('an_uncommitted_change_is_compared_together_with_the_commits', '-', [])
add(md, '| c | C | missed | check |\n')
t.expect('a_committed_and_an_uncommitted_row_are_both_counted', '-', ['corpus copies disagree: ${md} gains 2 row(s), ${js} gains 1 (a new row goes in both)'])
t.repo('main_moved')
g(['branch', '-q', '--set-upstream-to=main'])
add('README.md', 'x\n')
commit('c')
g(['checkout', '-q', 'main'])
add(md, '| b | B | missed | check |\n')
commit('other')
g(['checkout', '-q', 'pr'])
t.expect('rows_the_upstream_gained_since_are_not_this_change', '-', [])
t.cloned('unpushed_remote', '')
add(md, '| b | B | missed | check |\n')
commit('c')
t.expect('with_no_upstream_unpushed_rows_are_compared_with_the_default_branch_of_origin',
	'-', ['corpus copies disagree: ${md} gains 1 row(s), ${js} gains 0 (a new row goes in both)'])
t.repo('untracked')
g(['branch', '-q', '--set-upstream-to=main'])
// The data file leaves the commit and stays in the folder, where git no longer tracks it.
g(['rm', '-q', '--cached', js])
g(['-c', 'user.name=c', '-c', 'user.email=c@x', '-c', 'commit.gpgsign=false', 'commit', '-q', '-m',
	'c'])
t.expect('an_untracked_copy_is_no_uncommitted_change', '-', ['corpus copies disagree: ${md} gains 0 row(s), ${js} gains -1 (a new row goes in both)'])

println('a git call that fails is a problem')
corpus := 'so the corpus rows were not compared'
skills := 'so the lines added to the skills were not measured'
t.repo('diff_md')
add(md, '| b | B | missed | check |\n')
drop_object('HEAD:${md}')
t.failed('a_failed_diff_of_the_table', [['`git diff ', corpus]])
t.repo('diff_js')
put(js, js_head + js_row + js_row + js_tail)
drop_object('HEAD:${js}')
t.failed('a_failed_diff_of_the_data', [['`git diff ', corpus]])
t.repo('diff_skill')
add(skill, 'x'.repeat(101) + '\n')
drop_object('HEAD:${skill}')
t.failed('a_failed_diff_of_the_skills', [['`git diff ', skills]])
t.repo('walk')
g(['branch', '-q', '--set-upstream-to=main'])
add('README.md', 'x\n')
commit('one')
add('README.md', 'y\n')
commit('two')
add('README.md', 'z\n')
commit('three')
drop_object('HEAD~2')
t.failed('a_failed_merge_base', [['`git merge-base ', skills], ['`git merge-base ', corpus]])
t.repo('walk_head')
add('README.md', 'x\n')
commit('one')
drop_object('HEAD~1')
t.failed('a_log_that_fails', [['`git log ', skills], ['`git log ', corpus]])
t.repo('broken_config')
add('.git/config', '[broken\n')
t.failed('a_config_git_cannot_read', [['`git rev-parse ', skills], ['`git rev-parse ', corpus]])

println('answers of git that are no and no failure')
t.repo('orphan')
g(['checkout', '-q', '--orphan', 'none_yet'])
t.expect('a_branch_with_no_commit', '-', [])
t.repo('detached')
g(['checkout', '-q', '--detach'])
t.expect('a_detached_head', '-', [])
t.repo('gone')
g(['branch', '-q', '--set-upstream-to=main'])
g(['branch', '-q', '-D', 'main'])
t.expect('an_upstream_that_is_gone', '-', [])
t.repo('not_stored')
g(['config', 'remote.bare.url', '/nowhere'])
g(['config', 'branch.pr.remote', 'bare'])
g(['config', 'branch.pr.merge', 'refs/heads/x'])
t.expect('an_upstream_with_no_tracking_branch', '-', [])
t.repo('unrelated')
g(['checkout', '-q', '--orphan', 'other'])
commit('other root')
g(['branch', '-q', '--set-upstream-to=main'])
t.expect('an_upstream_with_no_common_commit', '-', [])
t.repo('spoken')
os.setenv('LANGUAGE', 'de', true)
os.setenv('LC_ALL', 'de_DE.UTF-8', true)
t.expect('no_upstream_in_another_language', '-', [])
os.unsetenv('LANGUAGE')
os.unsetenv('LC_ALL')
os.setenv('GIT_TRACE', '1', true)
t.expect('no_upstream_with_tracing', '-', [])
// Exit 1 of merge-base is silent only with no trace on stderr.
t.repo('unrelated_traced')
g(['checkout', '-q', '--orphan', 'other'])
commit('other root')
g(['branch', '-q', '--set-upstream-to=main'])
os.setenv('GIT_TRACE', '1', true)
t.expect('an_upstream_with_no_common_commit_with_tracing', '-', [])
os.unsetenv('GIT_TRACE')
// Windows reads names without regard to case, so git_trace traces there too. Elsewhere git
// does not read it.
os.setenv('git_trace', '1', true)
t.expect('an_upstream_with_no_common_commit_with_tracing_in_lower_case', '-', [])
os.unsetenv('git_trace')
// Only git's trace variables are unset. `git diff` runs a clean filter on a changed file, so
// the filter shows what the hook's git passed on. On Windows the second name is one that V's
// to_upper makes GIT_TRACE and Windows reads as another name. Elsewhere it is left out: dash,
// the shell that may run the filter, drops a name that is not ASCII.
t.repo('kept_names')
g(['config', 'filter.seen.clean', "env > '${t.work}/seen'; cat"])
put('.git/info/attributes', skill + ' filter=seen\n')
add(skill, 'another rule\n')
mut kept := ['MY_GIT_TRACE']
if is_windows {
	kept << 'g\u0131t_trace'
}
for name in kept {
	os.setenv(name, '1', true)
}
// A call unsets every trace variable, not one: there are more here than the hook has git calls
// before the diff that runs the filter.
for i in 0 .. 64 {
	os.setenv('GIT_TRACE_SEEN_${i}', '1', true)
}
t.expect('a_changed_skill_with_a_clean_filter', '-', [])
seen := (os.read_file(t.work + '/seen') or { '' }).split_into_lines()
t.check('the_filter_ran_under_the_hook', 'LC_ALL=C' in seen, 'seen: ${seen}')
t.check('a_name_that_only_holds_git_trace_is_kept', 'MY_GIT_TRACE=1' in seen, 'not seen')
left := seen.filter(it.starts_with('GIT_TRACE_SEEN_'))
t.check('every_trace_variable_is_unset', left.len == 0, 'left: ${left}')
for i in 0 .. 64 {
	os.unsetenv('GIT_TRACE_SEEN_${i}')
}
if is_windows {
	t.check('a_name_windows_reads_apart_from_git_trace_is_kept', 'g\u0131t_trace=1' in seen, 'not seen')
}
for name in kept {
	os.unsetenv(name)
}
// Elsewhere git_trace in lower case is another variable, so it is passed on.
if !is_windows {
	os.setenv('git_trace_note', '1', true)
	t.expect('a_changed_skill_with_a_lower_case_name', '-', [])
	passed := (os.read_file(t.work + '/seen') or { '' }).split_into_lines()
	t.check('a_lower_case_name_is_kept_elsewhere', 'git_trace_note=1' in passed, 'not seen')
	os.unsetenv('git_trace_note')
}

// A folder of the git folder has no work tree, so there is nothing to compare.
t.repo('no_work_tree')
put('.git/inner/' + html, page_of('7'))
put('.git/inner/' + js, js_head + js_tail)
os.chdir('.git/inner') or { panic(err) }
t.expect('a_folder_with_no_work_tree', '-', [])
// A stand-in git. A call whose arguments hold STAND_CALL prints STAND_OUT, says STAND_ERR and
// ends with STAND_CODE; with STAND_GONE set it is answered by git, and the stand-in takes itself
// off the PATH.
os.mkdir_all(t.work + '/shim') or { panic(err) }
os.write_file(t.work + '/shim_git.v', "import os

fn main() {
	if os.args[1..].join(' ').contains(os.getenv('STAND_CALL')) {
		if os.getenv('STAND_GONE') == '' {
			print(os.getenv('STAND_OUT'))
			if os.getenv('STAND_ERR') != '' {
				eprintln(os.getenv('STAND_ERR'))
			}
			exit(os.getenv('STAND_CODE').int())
		}
		os.mv(os.executable(), os.executable() + '.away') or { exit(99) }
	}
	mut p := os.new_process(os.getenv('REAL_GIT'))
	p.set_args(os.args[1..])
	p.wait()
	exit(p.code)
}
") or { panic(err) }
shim_name := if is_windows { 'git.exe' } else { 'git' }
shim := os.exec([@VEXE, '-o', t.work + '/shim/' + shim_name, t.work + '/shim_git.v'])
if shim.exit_code != 0 {
	eprintln('cannot build the stand-in git: ${shim.output}')
	exit(2)
}
t.repo('merge_base_words')
old_path := os.getenv('PATH')
os.setenv('REAL_GIT', os.find_abs_path_of_executable('git') or { panic(err) }, true)
os.setenv('PATH', t.work + '/shim' + os.path_delimiter + old_path, true)

for stand_code in ['1', '128'] {
	stand(' merge-base ', stand_code, '', 'could not start git')
	t.failed('a_merge_base_that_fails_with_exit_${stand_code}', [
		['could not start git, so', skills],
		['could not start git, so', corpus],
	])
}
// Each answer of git that means no needs its exit code and its words, or its silence.
for name, a in {
	'a_merge_base_that_prints_nothing':   [' merge-base ', '0', '', '']
	'a_merge_base_that_fails_and_prints': [' merge-base ', '128', 'abc123', 'broken']
	'a_merge_base_silent_with_exit_2':    [' merge-base ', '2', '', '']
	'upstream_words_with_exit_1':         [' merge-base ', '1', '', 'no upstream configured for branch']
	'upstream_words_with_exit_129':       [' merge-base ', '129', '',
		'no upstream configured for branch']
	'no_repo_words_with_exit_1':          [' --is-inside-work-tree', '1', '', 'not a git repository']
	'no_repo_words_with_exit_129':        [' --is-inside-work-tree', '129', '', 'not a git repository']
	'no_commit_words_with_exit_1':        [' log -1 ', '1', '', 'does not have any commits yet']
	'no_commit_words_with_exit_129':      [' log -1 ', '129', '', 'does not have any commits yet']
} {
	stand(a[0], a[1], a[2], a[3])
	call := '`git ' + if a[0] == ' merge-base ' {
		'merge-base '
	} else if a[0] == ' log -1 ' {
		'log '
	} else {
		'rev-parse '
	}
	t.failed(name, [[call, skills], [call, corpus]])
}
// git is gone after the last call that finds where the change starts, so the diff cannot run.
g(['branch', '-q', '--set-upstream-to=main'])
stand(' merge-base ', '0', '', '')
os.setenv('STAND_GONE', '1', true)
os.setenv('PATH', t.work + '/shim', true)
t.failed('git_gone_before_the_diff', [['git is not on PATH', skills], ['git is not on PATH', corpus]])
os.unsetenv('STAND_GONE')
os.mv(t.work + '/shim/' + shim_name + '.away', t.work + '/shim/' + shim_name) or { panic(err) }
os.setenv('PATH', old_path, true)
// With no skill file there is nothing to measure, so only the corpus says what it could not read.
t.repo('failed_diff_without_skills')
g(['rm', '-q', skill])
commit('no skills')
add(md, '| b | B | missed | check |\n')
drop_object('HEAD:${md}')
t.failed('no_skill_file_and_a_failed_diff', [['`git diff ', corpus]])
// Four tracing variables at once, and merge-base still has to answer with no word.
t.repo('unrelated_traced_four_ways')
g(['checkout', '-q', '--orphan', 'other'])
commit('other root')
g(['branch', '-q', '--set-upstream-to=main'])
traces := ['GIT_TRACE', 'GIT_TRACE_SETUP', 'GIT_TRACE_PERFORMANCE', 'GIT_TRACE2']
for name in traces {
	os.setenv(name, '1', true)
}
t.expect('an_upstream_with_no_common_commit_traced_four_ways', '-', [])
for name in traces {
	os.unsetenv(name)
}
// git also traces on a [trace2] setting of the global config, which unsetting variables does not
// stop.
// Each control sees that this git writes beside its silent answer under that setting.
for key in ['normalTarget', 'perfTarget', 'eventTarget'] {
	t.repo('unrelated_config_${key}')
	g(['checkout', '-q', '--orphan', 'other'])
	commit('other root')
	g(['branch', '-q', '--set-upstream-to=main'])
	config := t.work + '/trace2_${key}'
	put(config, os.read_file(t.work + '/no_config')! + '[trace2]\n\t${key} = 2\n')
	os.setenv('GIT_CONFIG_GLOBAL', config, true)
	traced := start('git', ['merge-base', 'main', 'HEAD'])
	t.check('control_git_traces_on_${key}', traced.code == 1 && traced.out == '' && traced.err != '',
		'exit ${traced.code}: ${traced.out}${traced.err}')
	t.expect('an_upstream_with_no_common_commit_with_${key}_configured', '-', [])
	os.setenv('GIT_CONFIG_GLOBAL', t.work + '/no_config', true)
}

// Settings and attributes that would colour, replace or hide the lines of a diff.
println('a diff is read as git compares it')
table_only := 'corpus copies disagree: ${md} gains 1 row(s), ${js} gains 0 (a new row goes in both)'
over := long_line('skills/a/SKILL.md:2', 101, 'x'.repeat(80))
for name, set in {
	'colour':              ['color.ui', 'always']
	'an_external_diff':    ['diff.external', 'true']
	'a_textconv':          ['diff.quiet.textconv', 'true']
	'a_no_diff_attribute': ['core.safecrlf', 'false']
} {
	t.repo('hidden_' + name)
	g(['config', set[0], set[1]])
	if name == 'a_textconv' {
		put('.git/info/attributes', '${md} diff=quiet\n${js} diff=quiet\n${skill} diff=quiet\n')
	}
	if name == 'a_no_diff_attribute' {
		put('.git/info/attributes', '${md} -diff\n${js} -diff\n${skill} -diff\n')
	}
	add(md, '| b | B | missed | check |\n')
	add(skill, 'x'.repeat(101) + '\n')
	t.expect('${name}_hides_nothing', '-', [over, table_only])
	put(js, js_head + js_row + js_row + js_tail)
	t.expect('${name}_shows_the_data_row', '-', [over])
}

// A setting that joins near hunks would put unchanged lines between the added ones.
t.repo('joined_hunks')
lines := ['l1', 'l2', 'l3', 'l4', 'l5', 'l6', 'l7']
put(skill, lines.join('\n') + '\nrev 7\n')
commit('seven lines')
g(['branch', '-q', '-f', 'main', 'HEAD'])
g(['branch', '-q', '--set-upstream-to=main'])
g(['config', 'diff.interHunkContext', '10'])
mut changed := lines.clone()
changed[1] = 'x'.repeat(101)
changed[5] = 'x'.repeat(101)
put(skill, changed.join('\n') + '\nrev 7\n')
t.expect('joined_hunks_keep_their_line_numbers', '-', [
	long_line('skills/a/SKILL.md:2', 101, 'x'.repeat(80)),
	long_line('skills/a/SKILL.md:6', 101, 'x'.repeat(80)),
])

// A long line is found whatever the skill's folder is called.
mut folders := {
	'a_name_that_is_not_ascii': 'é'
	'a_name_with_a_space':      'a b'
	'a_name_with_a_bracket':    '[x]'
}
if !is_windows {
	folders['a_name_with_a_quote'] = 'q"q'
}
for name, folder in folders {
	t.repo('folder_' + name)
	file := 'skills/${folder}/SKILL.md'
	put(file, 'a rule (rev 7)\n')
	commit('a skill')
	g(['branch', '-q', '-f', 'main', 'HEAD'])
	g(['branch', '-q', '--set-upstream-to=main'])
	add(file, 'x'.repeat(101) + '\n')
	t.expect(name, '-', [long_line('${file}:2', 101, 'x'.repeat(80))])
}

// `[a]` is a folder of its own, not the pattern that also matches the folder `a`.
t.repo('folder_that_reads_as_a_pattern')
put('skills/[a]/SKILL.md', 'a rule (rev 7)\n')
commit('a second skill')
g(['branch', '-q', '-f', 'main', 'HEAD'])
g(['branch', '-q', '--set-upstream-to=main'])
add(skill, 'x'.repeat(101) + '\n')
t.expect('a_folder_name_is_no_pattern', '-', [long_line('skills/a/SKILL.md:2', 101, 'x'.repeat(80))])

// The header line of a diff starts with a `+` too, and here it is over the limit.
t.repo('folder_with_a_long_name')
long_folder := 'skills/' + 'n'.repeat(100) + '/SKILL.md'
put(long_folder, 'a rule (rev 7)\n')
commit('a skill')
g(['branch', '-q', '-f', 'main', 'HEAD'])
g(['branch', '-q', '--set-upstream-to=main'])
add(long_folder, 'short\n')
t.expect('a_long_folder_name_is_no_long_line', '-', [])
// With no skill file at all, nothing asks where the change starts for the sake of long lines.
t.repo('no_skill_and_a_broken_config')
os.rmdir_all('skills') or { panic(err) }
add('.git/config', '[broken\n')
t.failed('no_skill_file_and_a_git_that_fails', [['`git rev-parse ', corpus]])

// A node that ends with a failure has checked nothing.
os.mkdir_all(t.work + '/fake node') or { panic(err) }
os.write_file(t.work + '/fake_node.v', "import os

fn main() {
	print(os.getenv('NODE_SAYS'))
	exit(os.getenv('NODE_CODE').int())
}
") or { panic(err) }
node_name := if is_windows { 'node.exe' } else { 'node' }
fake := os.exec([@VEXE, '-o', t.work + '/fake node/' + node_name, t.work + '/fake_node.v'])
if fake.exit_code != 0 {
	eprintln('cannot build the stand-in node: ${fake.output}')
	exit(2)
}
t.repo('node_fails')
node_path := os.getenv('PATH')
os.setenv('PATH', t.work + '/fake node' + os.path_delimiter + node_path, true)
os.setenv('NODE_CODE', '3', true)
unchecked := '`node` ended with exit 3, so the page and the data file were not checked'
t.expect('a_node_that_fails_in_silence', '-', [unchecked])
os.setenv('NODE_SAYS', 'boom', true)
nf := start(t.check, ['.'])
t.check('a_node_that_fails_with_words', nf.code == 1 && nf.out == '- ${unchecked}\nboom\n',
	'exit ${nf.code}; printed: ${nf.out}')
os.setenv('NODE_CODE', '0', true)
os.setenv('NODE_SAYS', '', true)
t.expect('a_node_that_passes', '-', [])
os.setenv('PATH', node_path, true)
os.unsetenv('NODE_SAYS')
os.unsetenv('NODE_CODE')

println('what node finds')
if has_node {
	t.repo('js_broken')
	put(js, js_head + js_row)
	n1 := start(t.check, ['.'])
	t.check('a_data_file_that_does_not_parse', n1.code == 1
		&& n1.out.starts_with('- ./${js} does not parse: ') && n1.out.count('\n') == 1 && n1.err == '',
		'exit ${n1.code}; printed: ${n1.out}; on stderr: ${n1.err}')
	t.repo('js_no_array')
	put(js, 'const MISS_ROWS = {rows: [\n' + js_row + ']};\n')
	t.expect('a_data_file_with_no_array', '-', ['./${js} does not parse: MISS_ROWS is not an array'])
	t.repo('js_missing')
	os.rm(js) or { panic(err) }
	n2 := start(t.check, ['.'])
	t.check('a_missing_data_file', n2.code == 1 && n2.out.starts_with('- corpus copies disagree: ${md} gains 0 row(s), ${js} gains -1 (a new row goes in both)\n- ./${js} does not parse: '),
		'exit ${n2.code}; printed: ${n2.out}; on stderr: ${n2.err}')
	t.repo('page_script')
	add(html, '<script>var ok = 1;</script>\n<script>var = ;</script>\n')
	n3 := start(t.check, ['.'])
	t.check('a_page_script_that_does_not_parse', n3.code == 1
		&& n3.out.starts_with('- page script does not parse: ') && n3.out.count('\n') == 1,
		'exit ${n3.code}; printed: ${n3.out}; on stderr: ${n3.err}')
	t.repo('page_divs')
	add(html, '<div class="x"><div>\n')
	t.expect('a_page_with_more_div_than_closing_div', '-', ['page has 3 <div> and 1 </div>'])
	t.repo('all_at_once')
	put(skill, 'a rule (rev 8) and $2\n')
	add(md, '| b | B | missed |\n')
	add(html, '<div>\n')
	t.expect('the_order_of_the_lines', '-', [below('7', '8'), no_entry('8'), no_item('8'),
		'skills/a/SKILL.md:1 has a $ and a digit, which skill loading replaces with an argument; reword it: a rule (rev 8) and $2',
		'${md} row has 3 cells: | b | B | missed |${need}',
		'corpus copies disagree: ${md} gains 1 row(s), ${js} gains 0 (a new row goes in both)',
		'page has 2 <div> and 1 </div>'])
} else {
	println('  not run: node is not on PATH (5 cases of what node finds, and the order of the lines)')
}
if is_windows {
	println('  not run on Windows: a machine with no node')
} else {
	// A PATH that holds git and nothing else.
	t.repo('no_node')
	add(html, '<div>\n')
	git_exe := os.find_abs_path_of_executable('git') or { panic(err) }
	os.mkdir_all(t.work + '/only_git') or { panic(err) }
	os.symlink(git_exe, t.work + '/only_git/git') or { panic(err) }
	path := os.getenv('PATH')
	os.setenv('PATH', t.work + '/only_git', true)
	t.expect('with_no_node_the_div_count_is_not_checked', '-', [])
	add(md, '| b | B | missed | check |\n')
	t.expect('with_no_node_the_rest_is_checked', '-', ['corpus copies disagree: ${md} gains 1 row(s), ${js} gains 0 (a new row goes in both)'])
	os.setenv('PATH', path, true)
}

// With no git to start, the check says that the skill lines were not measured and the corpus
// was not compared. (No node there either.)
t.repo('no_git')
os.mkdir_all(t.work + '/empty') or { panic(err) }
all_path := os.getenv('PATH')
os.setenv('PATH', t.work + '/empty', true)
t.expect('no_git_on_path', '-', [
	'git is not on PATH, so the lines added to the skills were not measured',
	'git is not on PATH, so the corpus rows were not compared',
])
os.setenv('PATH', all_path, true)
if has_node && !is_windows && os.getuid() != 0 {
	// What node writes on stderr is a problem too: here it cannot read the page.
	t.repo('page_unreadable')
	os.chmod(html, 0o000) or { panic(err) }
	n4 := start(t.check, ['.'])
	os.chmod(html, 0o644) or { panic(err) }
	t.check('what_node_says_on_stderr_is_a_problem', n4.code == 1 && n4.out.contains('EACCES')
		&& n4.err == '', 'exit ${n4.code}; printed: ${n4.out}; on stderr: ${n4.err}')
} else {
	println('  not run (needs node, and Linux or macOS as a user): what node says on stderr')
}

println('the arguments, and the checkout')
os.chdir(t.work + '/in_step') or { panic(err) }
for name, args in {
	'no_arguments':              []string{}
	'an_empty_folder':           ['']
	'an_empty_folder_and_a_rev': ['', '8']
} {
	u := start(t.check, args)
	t.check(name, u.code == 1 && u.out == ''
		&& u.err == 'check_reference: usage: check_reference.vsh <checkout> [rev]\n', 'exit ${u.code}; printed: ${u.out}; on stderr: ${u.err}')
}
extra := start(t.check, ['.', '6', 'more'])
t.check('a_third_argument_is_passed_over', extra.code == 0 && extra.out == '', 'exit ${extra.code}: ${extra.out}${extra.err}')
os.chdir(t.work) or { panic(err) }
far := start(t.check, [t.work + '/page_below'])
t.check('the_checkout_by_its_full_path', far.code == 1 && far.out.starts_with('- ' + below('7', '8')),
	'exit ${far.code}: ${far.out}${far.err}')
far_rows := start(t.check, [t.work + '/row_md_only'])
t.check('the_corpus_of_a_checkout_given_by_its_full_path', far_rows.code == 1
	&& far_rows.out == '- corpus copies disagree: ${md} gains 1 row(s), ${js} gains 0 (a new row goes in both)\n',
	'exit ${far_rows.code}: ${far_rows.out}${far_rows.err}')
gone := start(t.check, [t.work + '/no_such_folder', '8'])
t.check('a_folder_that_is_not_there_has_no_page', gone.code == 0 && gone.out == '', 'exit ${gone.code}: ${gone.out}${gone.err}')
// A folder with a page and no repository: the page is checked, the corpus is not compared.
put(t.work + '/plain/' + html, page_of('7'))
put(t.work + '/plain/' + js, js_head + js_tail)
t.check('a_folder_that_is_no_repository', start(t.check, [t.work + '/plain', '7']).code == 0
	&& start(t.check, [t.work + '/plain', '8']).out.starts_with('- ' + below('7', '8')), 'see the two runs')

println('started with v, as the PR check starts it')
os.chdir(t.work + '/page_below') or { panic(err) }
v1 := start(@VEXE, [script, '.', ''])
t.check('v_reports_a_page_below', v1.code == 1 && v1.out.starts_with('- ' + below('7', '8')),
	'exit ${v1.code}: ${v1.out}${v1.err}')

os.chdir(repo_root) or { panic(err) }
os.rmdir_all(t.work) or {}
println('=== check_reference: ${t.n - t.fails} passed, ${t.fails} failed ===')
if t.fails > 0 {
	exit(1)
}
