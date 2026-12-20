#!/usr/bin/env -S v

// Cases for tools/pr_comments.vsh. Nothing reaches GitHub: a small program named `gh`, first on
// PATH, answers from files, and git is told to read https://github.com/ from a scratch folder.
//
// Usage: v tests/pr_comments/run.vsh      (from anywhere; exits 1 when a case fails)
//
// The command is built once. It builds the real runner and the real detectors, as a user's run
// does. Each case starts from `answers`, the files of a pull request with one commit.
import os
import x.json2

const repo = os.real_path(os.join_path(@DIR, '..', '..')).replace('\\', '/')
const exe_end = if os.user_os() == 'windows' { '.exe' } else { '' }
const pull = 'repos/o/r/pulls/7'
const marker = '<!-- review-tools pr_comments '

// gh_source answers `gh api <path>` with the file of that name, or with `<name>.2` when there is
// one and the path was asked before; it keeps the body of a POST in posted.json.
const gh_source = r"import os

fn main() {
	data := os.getenv('GH_DATA')
	args := os.args[1..]
	if args[1] == '-X' {
		if os.exists(data + '/refuse') {
			eprintln('HTTP 422')
			exit(1)
		}
		os.write_file(data + '/posted_to', args[3])!
		os.cp(args[5], data + '/posted.json')!
		println('{" + '"html_url":"https://example.test/review"' + r"}')
		return
	}
	name := data + '/' + args[1].replace_each(['/', '_', '?', '_', '&', '_', '=', '_'])
	asked := name + '.asked'
	file := if os.exists(asked) && os.exists(name + '.2') { name + '.2' } else { name }
	os.write_file(asked, '')!
	print(os.read_file(file) or {
		eprintln('HTTP 404 ' + args[1])
		exit(1)
	})
}
"

struct T {
mut:
	work string
	tool string
	data string
	base string
	head string
	n    int
	bad  int
}

fn (mut t T) check(name string, ok bool, detail string) {
	t.n++
	if ok {
		println('  ok: ${name}')
	} else {
		println('  FAIL: ${name}: ${detail}')
		t.bad++
	}
}

// must runs `cmd` in `dir` and returns what it printed, or stops the run.
fn must(dir string, cmd []string) string {
	old := os.getwd()
	os.chdir(dir) or { panic(err) }
	res := os.exec(cmd)
	os.chdir(old) or { panic(err) }
	if res.exit_code != 0 {
		eprintln('${cmd}: ${res.output}')
		exit(2)
	}
	return res.output.trim_space()
}

fn put(path string, text string) {
	os.mkdir_all(os.dir(path)) or { panic(err) }
	os.write_file(path, text) or { panic(err) }
}

// answer sets what GitHub says for `path`.
fn (t &T) answer(path string, text string) {
	put(t.data + '/' + path.replace_each(['/', '_', '?', '_', '&', '_', '=', '_']), text)
}

// the_pull is the answer for the pull request itself.
fn the_pull(state string, base string, head string) string {
	return '{"state":"${state}","title":"a title","base":{"sha":"${base}"},"head":{"sha":"${head}"}}'
}

// file_entry is one entry of the list of changed files.
fn file_entry(name string, status string, patch string) string {
	shown := if patch == '' { 'null' } else { json2.encode(patch) }
	return '{"filename":${json2.encode(name)},"status":"${status}","changes":${patch.count('\n') + 1},"patch":${shown}}'
}

// answers starts a case: an open pull request whose files are `files`, with no comment yet.
fn (mut t T) answers(files []string) {
	t.data = t.work + '/data'
	os.rmdir_all(t.data) or {}
	os.setenv('GH_DATA', t.data, true)
	t.answer('user', '{"login":"me"}')
	t.answer(pull, the_pull('open', t.base, t.head))
	t.answer('repos/o/r/compare/${t.base}...${t.head}', '{"merge_base_commit":{"sha":"${t.base}"}}')
	t.answer('${pull}/files?per_page=100&page=1', '[${files.join(',')}]')
	t.answer('${pull}/comments?per_page=100&page=1', '[]')
}

// start runs the command and returns its exit code and output.
fn (t &T) start(args ...string) os.Result {
	mut cmd := [t.tool]
	cmd << args
	return os.exec(cmd)
}

// posted gives the review that was sent, or none.
fn (t &T) posted() ?map[string]json2.Any {
	text := os.read_file(t.data + '/posted.json') or { return none }
	return (json2.decode[json2.Any](text) or { return none }).as_map()
}

// text_at reads the text of `key`.
fn text_at(m map[string]json2.Any, key string) string {
	return (m[key] or { return '' }).str()
}

// leftovers counts the private folders of the command in the temp folder.
fn leftovers() int {
	return (os.ls(os.temp_dir()) or { []string{} }).filter(it.starts_with('pr_comments_')).len
}

mut t := T{}
t.work = os.join_path(os.vtmp_dir(), 'pr_comments_test_${os.getpid()}').replace('\\', '/')
os.rmdir_all(t.work) or {}
put(t.work + '/gh.v', gh_source)
os.mkdir_all(t.work + '/bin') or { panic(err) }
// A temp folder of its own, so that only this run's folders are counted.
os.mkdir_all(t.work + '/tmp') or { panic(err) }
must(t.work, [@VEXE, '-o', t.work + '/bin/gh' + exe_end, t.work + '/gh.v'])
t.tool = t.work + '/pr_comments' + exe_end
must(t.work, [@VEXE, '-skip-running', '-o', t.tool, repo + '/tools/pr_comments.vsh'])
for name in ['TMPDIR', 'TMP', 'TEMP'] {
	os.setenv(name, t.work + '/tmp', true)
}
os.setenv('PATH', t.work + '/bin' + os.path_delimiter + os.getenv('PATH'), true)
os.setenv('DETECT_V', @VEXE, true)
for name in ['GIT_DIR', 'GIT_WORK_TREE'] {
	os.unsetenv(name)
}
os.setenv('GIT_CONFIG_COUNT', '1', true)
os.setenv('GIT_CONFIG_KEY_0', 'url.file:///${t.work.trim_left('/')}/remote/.insteadOf', true)
os.setenv('GIT_CONFIG_VALUE_0', 'https://github.com/', true)

// The pull request: x.v gains two functions whose doc comment names another one, and a line that
// compares a number as text. y.md is a doc.
git := ['git', '-c', 'user.name=t', '-c', 'user.email=t@x', '-c', 'commit.gpgsign=false']
origin := t.work + '/remote/o/r'
old := 'module x\n\nfn old() {\n}\n'
added := '\n// read_frame reads for @someone ``` <b>.\nfn first() {\n}\n' +
	"\n// write_frame writes.\nfn second(header string) bool {\n\treturn header == '7'\n}\n" +
	'\n// It reads.\nfn third() {\n}\n'
put(origin + '/x.v', old)
must(origin, ['git', 'init', '-q', '.'])
must(origin, ['git', 'config', 'uploadpack.allowAnySHA1InWant', 'true'])
must(origin, ['git', 'add', '.'])
mut commit := git.clone()
commit << ['commit', '-q', '-m', 'base']
must(origin, commit)
t.base = must(origin, ['git', 'rev-parse', 'HEAD'])
put(origin + '/x.v', old + added)
put(origin + '/y.md', 'The tool runs.\n')
must(origin, ['git', 'add', '.'])
must(origin, commit)
t.head = must(origin, ['git', 'rev-parse', 'HEAD'])
// patch_of makes the patch GitHub shows, as git gives it from its first hunk on.
diff := must(origin, ['git', 'diff', t.base, t.head, '--', 'x.v'])
x_patch := diff[diff.index('\n@@ ') or { panic('no hunk') } + 1..]
x_entry := file_entry('x.v', 'modified', x_patch)

println('controls')
t.answers([x_entry])
preview := t.start('o/r#7')
t.check('a preview shows both new lines', preview.exit_code == 0
	&& preview.output.contains('----- x.v:7 -----') && preview.output.contains('----- x.v:11 -----'),
	'exit ${preview.exit_code}: ${preview.output}')
t.check('a preview posts nothing', t.posted() == none && preview.output.contains('preview: nothing was posted'),
	preview.output)
// GitHub's diff decides which lines can take a comment, not the one git gives here.
t.answers([file_entry('x.v', 'modified', '@@ -4,0 +5,4 @@\n+\n+// read_frame reads.\n+fn first() {\n+}')])
part := t.start('o/r#7')
t.check('a line that is not in the diff GitHub shows is left out', part.output.contains('x.v:7 -')
	&& !part.output.contains('x.v:11 -'), part.output)
t.answers([x_entry])

println('posting')
posted_run := t.start('--post', 'https://github.com/o/r/pull/7/files?w=1#diff')
review := t.posted() or { map[string]json2.Any{} }
comments := (review['comments'] or { json2.Any([]json2.Any{}) }).as_array().map(it.as_map())
t.check('--post sends one review to the pull request', posted_run.exit_code == 0
	&& posted_run.output.contains('https://example.test/review')
	&& os.read_file(t.data + '/posted_to') or { '' } == '${pull}/reviews', 'exit ${posted_run.exit_code}: ${posted_run.output}')
t.check('the review is a plain comment on the head commit', text_at(review, 'event') == 'COMMENT'
	&& text_at(review, 'commit_id') == t.head, '${review}')
t.check('each comment names the file, the line and the new side', comments.len == 2
	&& comments.map(text_at(it, 'line')) == ['7', '11'] && comments.all(text_at(it, 'path') == 'x.v'
	&& text_at(it, 'side') == 'RIGHT'), '${comments}')
first := if comments.len > 0 { text_at(comments[0], 'body') } else { '' }
t.check('text of the pull request stays inside its code block', first.contains('\n````text\n')
	&& first.contains('\n````\n') && first.index('@someone') or { -1 } > first.index('````text') or { 0 }
	&& first.index('@someone') or { 0 } < first.index('\n````\n') or { -1 }, first)
t.check('a detector off the list is only counted', text_at(review, 'body').contains('`detect_misplaced_doc_comment` 1, `detect_numeric_text_compare` 1')
	&& !posted_run.output.contains('detect_numeric_text_compare`, a pattern'), text_at(review, 'body'))

println('a second run')
// left gives the comments of the review as GitHub lists them, written by `who`.
left := fn [comments] (who string, n int) string {
	return '[' + comments[..n].map('{"user":{"login":"${who}"},"body":${json2.encode(text_at(it, 'body'))}}').join(',') + ']'
}
t.answers([x_entry])
t.answer('${pull}/comments?per_page=100&page=1', left('me', 2))
again := t.start('--post', 'o/r#7')
t.check('comments left before are not posted again', again.exit_code == 0 && t.posted() == none
	&& again.output.contains('Already commented on earlier: 2'), 'exit ${again.exit_code}: ${again.output}')
t.answers([x_entry])
t.answer('${pull}/comments?per_page=100&page=1', left('me', 1))
t.start('--post', 'o/r#7')
second := (t.posted() or { map[string]json2.Any{} })['comments'] or { json2.Any([]json2.Any{}) }
t.check('only the new one is posted', second.as_array().map(text_at(it.as_map(), 'line')) == ['11'],
	'${second}')
t.answers([x_entry])
t.answer('${pull}/comments?per_page=100&page=1', left('other', 2))
t.start('--post', 'o/r#7')
other := (t.posted() or { map[string]json2.Any{} })['comments'] or { json2.Any([]json2.Any{}) }
t.check('a mark in the comment of another account hides nothing', other.as_array().len == 2, '${other}')
// A full first page, and the comments on the second one.
t.answers([x_entry])
t.answer('${pull}/comments?per_page=100&page=1', '[' + []string{len: 100, init: '{"user":{"login":"me"},"body":"no mark"}'}.join(',') + ']')
t.answer('${pull}/comments?per_page=100&page=2', left('me', 2))
t.start('--post', 'o/r#7')
t.check('a comment on the second page is seen', t.posted() == none, '')

println('nothing is posted')
t.answers([x_entry])
t.answer(pull + '.2', the_pull('open', t.base, t.base))
moved := t.start('--post', 'o/r#7')
t.check('when the head moved', moved.exit_code == 1 && t.posted() == none
	&& moved.output.contains('changed while the detectors ran'), 'exit ${moved.exit_code}: ${moved.output}')
t.answers([x_entry])
t.answer(pull + '.2', the_pull('closed', t.base, t.head))
shut := t.start('--post', 'o/r#7')
t.check('when it was closed meanwhile', shut.exit_code == 1 && t.posted() == none, 'exit ${shut.exit_code}')
t.answers([x_entry])
t.answer(pull, the_pull('closed', t.base, t.head))
closed := t.start('--post', 'o/r#7')
t.check('when it is closed', closed.exit_code == 1 && t.posted() == none
	&& closed.output.contains('is not open'), 'exit ${closed.exit_code}: ${closed.output}')
t.answers([file_entry('main.c', 'modified', '@@ -1 +1 @@\n-a\n+b')])
no_v := t.start('--post', 'o/r#7')
t.check('when no file is one the detectors read', no_v.exit_code == 0 && t.posted() == none
	&& no_v.output.contains('nothing to check'), 'exit ${no_v.exit_code}: ${no_v.output}')
t.answers([file_entry('y.md', 'added', '@@ -0,0 +1 @@\n+The tool runs.')])
doc := t.start('--post', 'o/r#7')
t.check('when every row is of a detector that is only counted', doc.exit_code == 0 && t.posted() == none
	&& doc.output.contains('`detect_external_behavior_claims` 1'), 'exit ${doc.exit_code}: ${doc.output}')
t.answers([x_entry])
put(t.data + '/refuse', '')
refused := t.start('--post', 'o/r#7')
t.check('when GitHub refuses, and the run says so', refused.exit_code == 1
	&& refused.output.contains('did not take the review'), 'exit ${refused.exit_code}: ${refused.output}')
t.answers([x_entry])
os.rm(t.data + '/repos_o_r_pulls_7_comments_per_page_100_page_1') or { panic(err) }
blind := t.start('--post', 'o/r#7')
t.check('when the comments left before cannot be read', blind.exit_code == 1 && t.posted() == none,
	'exit ${blind.exit_code}: ${blind.output}')

println('files')
t.answers([file_entry('x.v', 'modified', ''), file_entry('gone.v', 'removed', '@@ -1 +0,0 @@\n-a'),
	file_entry('../x.v', 'added', '@@ -0,0 +1 @@\n+a'),
	file_entry('-x.v', 'added', '@@ -0,0 +1 @@\n+a'),
	file_entry('a\\..\\x.v', 'added', '@@ -0,0 +1 @@\n+a')])
odd := t.start('o/r#7')
t.check('a file with no diff, a removed one and odd names are left out', odd.exit_code == 0
	&& odd.output.contains('(3 of another kind, 1 without a diff)'), 'exit ${odd.exit_code}: ${odd.output}')

println('arguments')
for bad in ['', 'o/r', 'o/r#', 'o/r#0', 'o/r#7x', 'o/r#-7', 'o#7', 'o/r/s#7', '../r#7', 'o/r?x#7',
	'https://github.com/o/r/issues/7', 'https://example.test/o/r/pull/7'] {
	res := t.start(bad)
	t.check('refused: "${bad}"', res.exit_code == 2 && res.output.contains('usage:'), 'exit ${res.exit_code}: ${res.output}')
}
t.check('refused: two pull requests', t.start('o/r#7', 'o/r#8').exit_code == 2, '')
gone := t.start('o/r#8')
t.check('a pull request that is not there', gone.exit_code == 1 && gone.output.contains('HTTP 404'),
	'exit ${gone.exit_code}: ${gone.output}')

println('many')
mut many := []string{}
for i in 0 .. 30 {
	many << ['+// read_frame reads ${i}.', '+fn f${i}() {', '+}']
}
put(origin + '/x.v', 'module x\n\n' + many.map(it[1..]).join('\n') + '\n')
must(origin, ['git', 'add', '.'])
must(origin, commit)
small := t.head
t.head = must(origin, ['git', 'rev-parse', 'HEAD'])
t.answers([file_entry('x.v', 'modified', '@@ -1,4 +1,92 @@\n module x\n \n-fn old() {\n-}\n' + many.join('\n'))])
t.start('--post', 'o/r#7')
lot := t.posted() or { map[string]json2.Any{} }
t.check('at most 25 comments, and the rest is counted', (lot['comments'] or { json2.Any('') }).as_array().len == 25
	&& text_at(lot, 'body').contains('over the limit of 25 comments: 5'), text_at(lot, 'body'))
t.head = small

println('text')
// A comment line longer than a row may be, with an escape character and a mark that turns text.
long := '// read_frame \x1b[31m \u202e ' + 'é'.repeat(400)
put(origin + '/x.v', 'module x\n\n${long}\nfn g() {\n}\n')
must(origin, ['git', 'add', '.'])
must(origin, commit)
t.head = must(origin, ['git', 'rev-parse', 'HEAD'])
t.answers([
	file_entry('x.v', 'modified', '@@ -1,4 +1,5 @@\n module x\n \n+${long}\n+fn g() {\n+}'),
	file_entry('lost.v', 'added', '@@ -0,0 +1 @@\n+module x'),
])
t.answer(pull, the_pull('open', t.base, t.head).replace('a title', 'a \\u001b[31m title'))
odd_text := t.start('--post', 'o/r#7')
sent := t.posted() or { map[string]json2.Any{} }
cut := ((sent['comments'] or { json2.Any([]json2.Any{}) }).as_array().map(text_at(it.as_map(), 'body')))[0] or { '' }
t.check('a long row is cut and keeps its letters', cut.contains('é…\n') && cut.len < 1100, cut)
t.check('control characters and direction marks are not sent or printed', cut.contains('read_frame ?[31m ? é')
	&& !odd_text.output.contains('\x1b') && odd_text.output.contains('a ?[31m title'), odd_text.output)
t.check('a file that is not in the head is named', text_at(sent, 'body').contains('skipped: lost.v'),
	text_at(sent, 'body'))

println('marks')
// marks_of gives the hidden marks in the output of a run.
marks_of := fn (out string) []string {
	return out.split_into_lines().filter(it.starts_with(marker)).map(it.all_after(marker).all_before(' '))
}
// The same function line under two branches of a $if, then the file with a line added on top.
twin := ['// read_frame reads.', 'fn twin() {', '}']
twins := '$if x ? {\n' + twin.join('\n') + '\n}\n$if !x ? {\n' + twin.join('\n') + '\n}\n'
mut found := [][]string{}
for top in ['module x\n', '// a note\nmodule x\n'] {
	put(origin + '/x.v', top + twins)
	must(origin, ['git', 'add', '.'])
	must(origin, commit)
	t.head = must(origin, ['git', 'rev-parse', 'HEAD'])
	lines := (top + twins).trim_space().split('\n')
	t.answers([file_entry('x.v', 'modified', '@@ -1,4 +1,${lines.len} @@\n' + lines.map('+' + it).join('\n'))])
	found << marks_of(t.start('o/r#7').output)
}
t.check('the same line twice in a file gets two marks', found[0].len == 2 && found[0][0] != found[0][1],
	'${found[0]}')
t.check('a line that moved keeps its mark', found[0] == found[1], '${found}')
t.check('no private folder is left', leftovers() == 0, '${leftovers()} left in ${os.temp_dir()}')
os.chdir(repo) or {}
os.rmdir_all(t.work) or {}
println('=== pr_comments: ${t.n - t.bad} passed, ${t.bad} failed ===')
exit(if t.bad > 0 { 1 } else { 0 })
