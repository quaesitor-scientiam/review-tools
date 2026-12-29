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

// graphify_source is a stand-in for `graphify`: it notes the folder it ran in and its arguments,
// then prints, says on stderr and exits as the files of the case tell it to.
const graphify_source = r"import os

fn main() {
	data := os.getenv('GH_DATA')
	os.write_file(data + '/graphify_ran', os.getwd() + '\n' + os.args[1..].join(' ') + '\n') or {}
	eprint(os.read_file(data + '/graphify_err') or { '' })
	print(os.read_file(data + '/graphify_out') or { '' })
	exit((os.read_file(data + '/graphify_code') or { '0' }).int())
}
"

// graphify_report is what `graphify pr` prints: the range, two folders of the user's machine, a
// blank line, and the report.
fn graphify_report(number string, base string, head string, body string) string {
	return 'pull request ${number}: ${base[..10]}..${head[..10]}\nits folder:          /home/localuser_marker/pr/${number}/head\nbranch point folder: /home/localuser_marker/pr/${number}/base\n\n${body}\n'
}

// summary_part is the summary of a printed review.
fn summary_part(out string) string {
	return out.all_after('----- summary -----\n').all_before('\n----- ')
}

// Down is a case where the section cannot be made: what graphify says and does, and what the
// reason in the review must hold.
struct Down {
	name   string
	folder string
	says   string
	code   int
	stub   bool
	want   string
}

struct T {
mut:
	work string
	tool string
	data string
	base string
	head string
	n    int
	bad  int
	pids []int // of the tool, one for each start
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

// Ran is what a program left: its exit code, its two streams and its process id.
struct Ran {
	code int
	out  string
	err  string
	pid  int
}

fn stderr_of(mut p os.Process) string {
	return p.stderr_slurp()
}

// run starts `cmd` in `dir`, or here when `dir` is empty, and waits for it to end. The two
// streams are read apart and at once, so that neither pipe fills while the other is read.
fn run(dir string, cmd []string) Ran {
	exe := os.find_abs_path_of_executable(cmd[0]) or {
		return Ran{127, '', '${cmd[0]}: no such program', 0}
	}
	mut p := os.new_process(exe)
	p.set_args(cmd[1..])
	p.set_work_folder(dir)
	p.set_redirect_stdio()
	p.run()
	err_reader := spawn stderr_of(mut p)
	out := p.stdout_slurp()
	err := err_reader.wait()
	p.wait()
	ran := Ran{p.code, out, err, p.pid}
	p.close()
	return ran
}

// open_files counts the descriptors this process holds. Windows has no /dev/fd: 0 there.
fn open_files() int {
	return (os.ls('/dev/fd') or { []string{} }).len
}

// must runs `cmd` in `dir` and returns what it printed on stdout, or stops the run. What it says
// on stderr, such as the trace of a git config, is shown only when it fails.
fn must(dir string, cmd []string) string {
	res := run(dir, cmd)
	if res.code != 0 {
		eprintln('${cmd}: ${res.out}${res.err}')
		exit(2)
	}
	return res.out.trim_space()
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

// start runs the command and returns its exit code, and its stdout followed by its stderr.
fn (mut t T) start(args ...string) os.Result {
	mut cmd := [t.tool]
	cmd << args
	res := run('', cmd)
	t.pids << res.pid
	return os.Result{
		exit_code: res.code
		output:    res.out + res.err
	}
}

// graphify_says sets what the stand-in graphify prints, how it exits and what it says on stderr.
// It is called after `answers`, which clears the folder.
fn (t &T) graphify_says(out string, code int, err string) {
	put(t.data + '/graphify_out', out)
	put(t.data + '/graphify_code', '${code}')
	put(t.data + '/graphify_err', err)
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

// leftovers counts the private folders that the runs of this test left in the temp folder. Their
// names hold the process id of the command. On macOS the temp folder is /tmp for every run.
fn (t &T) leftovers() int {
	mine := t.pids.map('pr_comments_${it}_')
	return (os.ls(os.temp_dir()) or { []string{} }).filter(fn [mine] (name string) bool {
		return mine.any(name.starts_with(it))
	}).len
}

mut t := T{}
// The checks of `must` below start this program again with this set, to see it end there. With
// `child`, the command that `must` runs is this program once more, which exits with -1: a negative
// code on Windows, and 255 elsewhere.
asked := os.getenv('PR_COMMENTS_MUST_FAIL')
if asked == 'exit' {
	exit(-1)
}
if asked != '' {
	mut failing := ['git', '--no-such-option']
	if asked == 'child' {
		os.setenv('PR_COMMENTS_MUST_FAIL', 'exit', true)
		failing = [os.executable()]
	}
	must('', failing)
	exit(0)
}

t.work = os.join_path(os.vtmp_dir(), 'pr_comments_test_${os.getpid()}').replace('\\', '/')
os.rmdir_all(t.work) or {}
put(t.work + '/gh.v', gh_source)
os.mkdir_all(t.work + '/bin') or { panic(err) }
// A temp folder of its own for what the runs write. On macOS os.temp_dir, which names the folder
// of the command, does not read TMPDIR.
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
// A global git config under which git writes to stderr on every call: what `must` returns is
// read as a hash and put into later commands, so none of that may be in it.
traced := t.work + '/traced.gitconfig'
put(traced, '[trace2]\n\tnormalTarget = 2\n')
global_config := os.getenv_opt('GIT_CONFIG_GLOBAL')
os.setenv('GIT_CONFIG_GLOBAL', traced, true)
mixed_up := os.exec(['git', '-C', origin, 'rev-parse', 'HEAD']).output.trim_space()
apart := must(origin, ['git', 'rev-parse', 'HEAD'])
if was := global_config {
	os.setenv('GIT_CONFIG_GLOBAL', was, true)
} else {
	os.unsetenv('GIT_CONFIG_GLOBAL')
}
t.check('git writes to stderr under the trace config', mixed_up != t.head, mixed_up)
t.check('what a setup command says on stderr is not in what it returns', apart == t.head, apart)
for how, said in {
	'git':   'no-such-option'
	'child': os.file_name(os.executable())
} {
	os.setenv('PR_COMMENTS_MUST_FAIL', how, true)
	ended := os.exec([os.executable()])
	// The child that exits -1 says nothing: git's words there would be of another failure.
	t.check('a setup command that fails ends the run (${how})', ended.exit_code == 2
		&& ended.output.contains(said) && ended.output.contains('no-such-option') == (how == 'git'),
		'${ended.exit_code} ${ended.output}')
}
os.unsetenv('PR_COMMENTS_MUST_FAIL')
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

println('declarations')
// trace: `graphify pr 7` prints `pull request 7: <base10>..<head10>`, two folder lines, a blank
// line and the report. With --declarations <folder> the run asks it in that folder, takes the
// report after the blank line when the range ends at the head reviewed, and shows it in a code
// block in the summary. The folder lines hold paths of the user's machine and are left out.
// controls: the good report must give the section, and a report of another commit must not.
os.mkdir_all(t.work + '/gbin') or { panic(err) }
put(t.work + '/graphify.v', graphify_source)
must(t.work, [@VEXE, '-o', t.work + '/gbin/graphify' + exe_end, t.work + '/graphify.v'])
clone := t.work + '/clone'
elsewhere := t.work + '/elsewhere'
ssh_clone := t.work + '/ssh_clone'
for dir, url in {
	clone:     'https://github.com/o/r.git'
	elsewhere: 'https://github.com/o/other.git'
	ssh_clone: 'git@github.com:O/R.git'
} {
	put(dir + '/a.txt', 'a\n')
	must(dir, ['git', 'init', '-q', '.'])
	must(dir, ['git', 'remote', 'add', 'origin', url])
}
// More on stderr than a pipe holds, before anything on stdout.
t.answers([])
t.graphify_says('out', 0, 'e'.repeat(1 << 20))
open_before := open_files()
filled := run('', [t.work + '/gbin/graphify' + exe_end])
t.check('no pipe to a program stays open', open_files() == open_before,
	'${open_before} before, ${open_files()} after')
t.check('a program that fills the stderr pipe is read to its end', filled.out == 'out'
	&& filled.err.len == 1 << 20, '${filled.out.len} and ${filled.err.len} bytes')
// A graphify of the machine running this must not answer for the stand-in, or for its absence.
plain_path := os.getenv('PATH').split(os.path_delimiter).filter(!os.exists(os.join_path(it,
	'graphify' + exe_end))).join(os.path_delimiter)
with_stub := t.work + '/gbin' + os.path_delimiter + plain_path
good_body := 'added (1)\n  x.first   // x.v:4\nchanged (1)\n  x.old   // x.v:3\n    called by x.caller   // x.v:9\n\nOnly .v files are compared, by the text of each declaration.'
good := graphify_report('7', t.base, t.head, good_body)
os.setenv('PATH', with_stub, true)
t.answers([x_entry])
t.graphify_says(good, 0, '')
decl := t.start('--declarations', clone, 'o/r#7')
dsum := summary_part(decl.output)
ran := (os.read_file(t.data + '/graphify_ran') or { '' }).replace('\\', '/').split_into_lines()
t.check('the flag adds the changed declarations to the summary', decl.exit_code == 0
	&& dsum.contains('Declarations the pull request changes') && dsum.contains('  x.first   // x.v:4')
	&& dsum.contains('called by x.caller'), 'exit ${decl.exit_code}: ${decl.output}')
t.check('graphify is asked for this pull request, in the folder named', ran.len >= 2
	&& ran[1] == 'pr 7' && os.real_path(ran[0]).replace('\\', '/') == os.real_path(clone).replace('\\', '/'),
	'${ran}')
t.check('the report is shown as code', dsum.contains('```text\nadded (1)\n'), dsum)
t.check('the comments on lines stay as they were', decl.output.contains('----- x.v:7 -----')
	&& decl.output.contains('----- x.v:11 -----') && dsum.contains('- Comments on lines: 2'), decl.output)
t.check('the folders of the machine are not shown', !decl.output.contains('localuser_marker'),
	decl.output)
t.answers([x_entry])
t.graphify_says(good, 0, '')
os.setenv('PATH', plain_path, true)
none_run := t.start('o/r#7')
os.setenv('PATH', with_stub, true)
t.check('without the flag graphify is not run', !os.exists(t.data + '/graphify_ran')
	&& !none_run.output.contains('Declarations'), none_run.output)
t.answers([x_entry])
t.graphify_says(good, 0, '')
dpost := t.start('--post', '--declarations', clone, 'o/r#7')
dbody := text_at(t.posted() or { map[string]json2.Any{} }, 'body')
t.check('a posted review carries the section', dpost.exit_code == 0
	&& dbody.contains('Declarations the pull request changes') && !dbody.contains('localuser_marker'),
	'exit ${dpost.exit_code}: ${dbody}')
t.answers([x_entry])
t.graphify_says(good, 0, '')
dssh := t.start('--declarations', ssh_clone, 'o/r#7')
t.check('an ssh address of the same repository, in other letters, is the same repository',
	summary_part(dssh.output).contains('Declarations the pull request changes'), dssh.output)
// What a pull request writes must not turn into a mention, a link, HTML or a longer block.
wide := 'x'.repeat(400)
report_rows := []string{len: 70, init: '  x.f${index}   // x.v:${index}'}
bad_body := 'added (72)\n  x.first   // x.v:4 ``` @someone <b>\n  ${wide}\n  esc\x1bseq\n' + report_rows.join('\n')
t.answers([x_entry])
t.graphify_says(graphify_report('7', t.base, t.head, bad_body), 0, '')
dbad := summary_part(t.start('--declarations', clone, 'o/r#7').output)
t.check('text of the report stays inside a code block no line of it can end', dbad.contains('````text\nadded (72)\n')
	&& dbad.index('@someone') or { -1 } > dbad.index('````text') or { 0 }
	&& dbad.index('@someone') or { 0 } < dbad.index('\n````\n') or { -1 }, dbad)
t.check('a long line is cut and a control character is replaced', !dbad.contains('x'.repeat(301))
	&& dbad.contains('…') && !dbad.contains('\x1b'), dbad)
t.check('only the first 60 lines are shown, and the rest is counted', dbad.contains('x.f55   //')
	&& !dbad.contains('x.f56   //') && dbad.contains('… and 14 more lines'), dbad)
// Reasons the section is missing; the review still goes out with the reason in plain words.
other_pr := graphify_report('8', t.base, t.head, good_body)
other_head := graphify_report('7', t.base, t.base, good_body)
no_blank := 'pull request 7: ${t.base[..10]}..${t.head[..10]}\nits folder: /home/localuser_marker/x\n'
empty_body := graphify_report('7', t.base, t.head, '')
short_head := 'pull request 7: ${t.base[..10]}..${t.head[..9]}\n\nadded (1)\n  x.f   // x.v:1\n'
downs := [
	Down{'graphify runs out of time (exit 124)', clone, good, 124, true, 'graphify ended after 10 minutes'},
	Down{'its report names the head in fewer than ten digits', clone, short_head, 0, true, 'could not be read'},
	Down{'graphify is not on the PATH', clone, good, 0, false, 'graphify is not on the PATH'},
	Down{'the folder is a clone of another repository', elsewhere, good, 0, true, 'is not a clone of o/r'},
	Down{'the folder is not there', t.work + '/nothing_here', good, 0, true, 'is not a clone of o/r'},
	Down{'graphify fails', clone, good, 1, true, 'graphify failed (exit 1)'},
	Down{'its report is of another pull request', clone, other_pr, 0, true, 'is not of this pull request at this commit'},
	Down{'its report is of another commit', clone, other_head, 0, true, 'is not of this pull request at this commit'},
	Down{'its report has no blank line', clone, no_blank, 0, true, 'could not be read'},
	Down{'its report is empty', clone, empty_body, 0, true, 'could not be read'},
	Down{'it prints nothing', clone, '', 0, true, 'could not be read'},
]
for d in downs {
	t.answers([x_entry])
	t.graphify_says(d.says, d.code, 'SECRETWORDS /home/localuser_marker/err')
	os.setenv('PATH', if d.stub { with_stub } else { plain_path }, true)
	dr := t.start('--post', '--declarations', d.folder, 'o/r#7')
	db := text_at(t.posted() or { map[string]json2.Any{} }, 'body')
	t.check('${d.name}: the review is posted, with the reason', dr.exit_code == 0
		&& db.contains('Declarations: not produced') && db.contains(d.want)
		&& !db.contains('Declarations the pull request changes') && db.contains('Comments on lines: 2'),
		'exit ${dr.exit_code}: ${dr.output} / ${db}')
	t.check('${d.name}: nothing of graphify, of the folder or of the machine is posted', !db.contains('SECRETWORDS')
		&& !db.contains('localuser_marker') && !db.contains(t.work), db)
}
os.setenv('PATH', with_stub, true)
t.answers([x_entry])
t.graphify_says(good, 0, '')
t.check('a flag with no folder is refused', t.start('o/r#7', '--declarations').exit_code == 2, '')
t.check('a flag given twice is refused', t.start('--declarations', clone, '--declarations', clone,
	'o/r#7').exit_code == 2, '')
// The section is context: it alone does not make a review worth posting.
t.answers([file_entry('y.md', 'added', '@@ -0,0 +1 @@\n+The tool runs.')])
t.graphify_says(good, 0, '')
dalone := t.start('--post', '--declarations', clone, 'o/r#7')
t.check('the section alone posts nothing', dalone.exit_code == 0 && t.posted() == none
	&& dalone.output.contains('Declarations the pull request changes'), 'exit ${dalone.exit_code}: ${dalone.output}')
os.setenv('PATH', plain_path, true)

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

println('findings of /vreview')
// findings_file writes a findings file for the pull request at `head` and gives its path.
findings_file := fn [t] (name string, head string, rows []string) string {
	path := t.work + '/' + name + '.json'
	put(path, '{"repo":"o/r","number":7,"head":"${head}","findings":[${rows.join(',')}]}')
	return path
}
// finding is one entry of a findings file.
finding := fn (verdict string, path string, line string, summary string) string {
	return '{"verdict":"${verdict}","path":${json2.encode(path)},"line":${line},"summary":${json2.encode(summary)},"scenario":"x is 0, then y"}'
}
// x.v of the pull request: line 1 is outside the diff, 3 is context, 7 and 11 are added.
rows := [
	finding('CONFIRMED', 'x.v', '11', 'the second frame is lost'),
	finding('CONFIRMED', 'x.v', '3', 'old is called twice'),
	finding('CONFIRMED', 'x.v', '1', 'outside the diff'),
	finding('CONFIRMED', 'z.v', '4', 'in a file the pull request does not change'),
	finding('CONFIRMED', 'x.v', '0', 'about no line'),
	finding('PLAUSIBLE', 'x.v', '7', 'maybe read twice'),
]
mixed := findings_file('mixed', t.head, rows)
t.answers([x_entry])
with_findings := t.start('--post', '--findings', mixed, 'o/r#7')
sent_f := t.posted() or { map[string]json2.Any{} }
got := (sent_f['comments'] or { json2.Any([]json2.Any{}) }).as_array().map(it.as_map())
t.check('confirmed findings on lines GitHub shows go first, then the detectors', with_findings.exit_code == 0
	&& got.map(text_at(it, 'line')) == ['11', '3', '7', '11'], 'exit ${with_findings.exit_code}: ${got.map(text_at(it, 'line'))} ${with_findings.output}')
f_body := if got.len > 0 { text_at(got[0], 'body') } else { '' }
t.check('a finding comment has its verdict, place, summary and scenario', f_body.starts_with('**[CONFIRMED]** `x.v:11` — the second frame is lost\n> Scenario: x is 0, then y\n')
	&& f_body.contains(marker), f_body)
summary_f := text_at(sent_f, 'body')
t.check('the other findings are listed in the summary', summary_f.contains('2 confirmed on lines, 3 confirmed elsewhere, 1 plausible')
	&& summary_f.contains('**[CONFIRMED]** `x.v:1` — outside the diff')
	&& summary_f.contains('**[CONFIRMED]** `z.v:4` — in a file')
	&& summary_f.contains('**[CONFIRMED]** `x.v` — about no line')
	&& summary_f.contains('**[PLAUSIBLE]** `x.v:7` — maybe read twice')
	&& !summary_f.contains('the second frame is lost'), summary_f)
// The second run: the summaries are worded otherwise, and both finding comments were left before.
reworded := findings_file('reworded', t.head, [
	finding('CONFIRMED', 'x.v', '11', 'frame two goes missing'),
	finding('CONFIRMED', 'x.v', '3', 'old runs two times'),
])
t.answers([x_entry])
t.answer('${pull}/comments?per_page=100&page=1', '[' + got[..2].map('{"user":{"login":"me"},"body":${json2.encode(text_at(it, 'body'))}}').join(',') + ']')
re_run := t.start('--post', '--findings', reworded, 'o/r#7')
re_sent := (t.posted() or { map[string]json2.Any{} })['comments'] or { json2.Any([]json2.Any{}) }
t.check('a finding worded otherwise is not posted again', re_sent.as_array().map(text_at(it.as_map(), 'line')) == [
	'7',
	'11',
]
	&& re_run.output.contains('Already commented on earlier: 2'), '${re_sent} ${re_run.output}')
// Text of a finding that GitHub would turn into a mention or a link stays inside code.
loud := findings_file('loud', t.head, [
	finding('CONFIRMED', 'x.v', '11', '@octocat breaks #12 and GH-3, see https://github.com/o/r/issues/1 and `kept @here` \u001b[31m'),
])
t.answers([x_entry])
t.start('--post', '--findings', loud, 'o/r#7')
loud_body := text_at(((t.posted() or { map[string]json2.Any{} })['comments'] or { json2.Any([]json2.Any{}) }).as_array()[0] or { json2.Any('') }.as_map(), 'body')
t.check('mentions and references in a finding are put in code', loud_body.contains('`@octocat` breaks `#12` and `GH-3,` see `https://github.com/o/r/issues/1` and `kept @here` `?[31m`')
	&& !loud_body.contains('\x1b'), loud_body)
// Plain words stay text. Code spans stay, also with a word at their end, and what is glued to one
// goes into code with it. A backtick that opens no code span must not pair with an added one.
words := findings_file('words', t.head, [
	finding('CONFIRMED', 'x.v', '11', 'see vlang/v/issues/1, www.a.b, (it\'s well-known) "12" — né: f() @a`b c`, `d`s.'),
	finding('CONFIRMED', 'x.v', '7', 'an unclosed ` then @octocat'),
	finding('CONFIRMED', 'x.v', '3', 'a ``b ```@octocat `'),
])
t.answers([x_entry])
t.start('--post', '--findings', words, 'o/r#7')
word_bodies := ((t.posted() or { map[string]json2.Any{} })['comments'] or { json2.Any([]json2.Any{}) }).as_array().map(text_at(it.as_map(), 'body'))
t.check('only plain words of a finding are text', (word_bodies[0] or { '' }).contains(' — see `vlang/v/issues/1,` `www.a.b,` (it\'s well-known) "12" — né: `f()` ``@a`b c`,`` `d`s.\n'),
	'${word_bodies}')
t.check('a stray backtick is put in code', (word_bodies[1] or { '' }).contains(' — an unclosed `` ` `` then `@octocat`\n'),
	'${word_bodies}')
t.check('a longer run of backticks closes no code span', (word_bodies[2] or { '' }).contains(' — a ``` ``b ``` ```` ```@octocat ```` `` ` ``\n'),
	'${word_bodies}')
// GitHub links seven or more digits of a commit's hash, digits only and letters only included.
hashes := findings_file('hashes', t.head, [
	finding('CONFIRMED', 'x.v', '11', 'since 4404478, eeeeedb. and re-eeeeedb but 440447 facade of decade-faced'),
])
t.answers([x_entry])
t.start('--post', '--findings', hashes, 'o/r#7')
hash_body := text_at(((t.posted() or { map[string]json2.Any{} })['comments'] or { json2.Any([]json2.Any{}) }).as_array()[0] or { json2.Any('') }.as_map(), 'body')
t.check('what may be the hash of a commit is put in code', hash_body.contains(' — since `4404478,` `eeeeedb.` and `re-eeeeedb` but 440447 facade of decade-faced\n'),
	hash_body)
// GitHub does not show a comment or a tag in prose, so `Array<T>` would lose its `<T>`.
html := findings_file('html', t.head, [
	finding('CONFIRMED', 'x.v', '11', 'first <!-- second --> Array<T> and `kept <i>` a > b'),
])
t.answers([x_entry])
t.start('--post', '--findings', html, 'o/r#7')
html_body := text_at(((t.posted() or { map[string]json2.Any{} })['comments'] or { json2.Any([]json2.Any{}) }).as_array()[0] or { json2.Any('') }.as_map(), 'body')
t.check('HTML in a finding is put in code', html_body.contains(' — first `<!--` second `-->` `Array<T>` and `kept <i>` a `>` b\n'),
	html_body)
// A backtick after a backslash opens no code span on GitHub, and a file name may hold line breaks.
escaped := findings_file('escaped', t.head, [
	finding('CONFIRMED', 'x.v', '11', 'a \\`@octocat\\` b'),
	finding('CONFIRMED', 'x\n\n@octocat.v', '1', 'odd name'),
])
t.answers([x_entry, file_entry('x\n\n@octocat.v', 'added', '@@ -0,0 +1 @@\n+a')])
t.start('--post', '--findings', escaped, 'o/r#7')
esc_sent := t.posted() or { map[string]json2.Any{} }
esc_bodies := (esc_sent['comments'] or { json2.Any([]json2.Any{}) }).as_array().map(text_at(it.as_map(), 'body'))
t.check('a mention between escaped backticks is put in code', (esc_bodies[0] or { '' }).contains('a `` \\`@octocat\\` `` b'),
	'${esc_bodies}')
t.check('a file name with line breaks stays on one line', (esc_bodies[1] or { '' }).starts_with('**[CONFIRMED]** `x??@octocat.v:1` — odd name'),
	'${esc_bodies}')
// A finding on a file the detectors do not read.
c_file := findings_file('c', t.head, [finding('CONFIRMED', 'main.c', '1', 'b is wrong')])
t.answers([file_entry('main.c', 'modified', '@@ -1 +1 @@\n-a\n+b')])
c_run := t.start('--post', '--findings', c_file, 'o/r#7')
c_sent := (t.posted() or { map[string]json2.Any{} })['comments'] or { json2.Any([]json2.Any{}) }
t.check('a finding on a file the detectors do not read is posted, with no detector run', c_run.exit_code == 0
	&& c_sent.as_array().map(text_at(it.as_map(), 'path')) == ['main.c'] && !c_run.output.contains('fetching'),
	'exit ${c_run.exit_code}: ${c_run.output}')
plausible_only := findings_file('plausible', t.head, [finding('PLAUSIBLE', 'main.c', '1', 'b may be wrong')])
t.answers([file_entry('main.c', 'modified', '@@ -1 +1 @@\n-a\n+b')])
p_run := t.start('--post', '--findings', plausible_only, 'o/r#7')
t.check('plausible findings alone post nothing', p_run.exit_code == 0 && t.posted() == none
	&& p_run.output.contains('**[PLAUSIBLE]** `main.c:1`'), 'exit ${p_run.exit_code}: ${p_run.output}')
// Files that must stop the run before anything is posted.
for name, bad_file in {
	'for another commit':            findings_file('stale', t.base, rows[..1])
	'for another pull':              mixed.replace('mixed', 'other_pull')
	'with an unknown verdict':       findings_file('verdict', t.head, [finding('LIKELY', 'x.v', '11', 'a')])
	'with no summary':               findings_file('empty', t.head, [finding('CONFIRMED', 'x.v', '11', ' ')])
	'with a line that is no number': findings_file('line', t.head, [finding('CONFIRMED', 'x.v', '"11a"', 'a')])
	'that is not there':             t.work + '/none.json'
	'that is no JSON':               t.work + '/gh.v'
} {
	if name == 'for another pull' {
		put(bad_file, os.read_file(mixed) or { '' }.replace('"number":7', '"number":8'))
	}
	t.answers([x_entry])
	res := t.start('--post', '--findings', bad_file, 'o/r#7')
	t.check('a findings file ${name} stops the run', res.exit_code == 1 && t.posted() == none,
		'exit ${res.exit_code}: ${res.output}')
}
t.check('refused: --findings with no file', t.start('o/r#7', '--findings').exit_code == 2, '')
t.check('refused: two findings files', t.start('--findings', mixed, '--findings', mixed, 'o/r#7').exit_code == 2,
	'')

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
t.answers([file_entry('x.v', 'modified', '@@ -1,4 +1,92 @@\n module x\n \n-fn old() {\n-}\n' + many.join('\n'))])
lot_findings := findings_file('lot', t.head, [finding('CONFIRMED', 'x.v', '4', 'a'),
	finding('CONFIRMED', 'x.v', '92', 'b')])
t.start('--post', '--findings', lot_findings, 'o/r#7')
lot2 := t.posted() or { map[string]json2.Any{} }
lines_sent := (lot2['comments'] or { json2.Any('') }).as_array().map(text_at(it.as_map(), 'line'))
t.answers([file_entry('x.v', 'modified', '@@ -1,4 +1,92 @@\n module x\n \n-fn old() {\n-}\n' + many.join('\n'))])
over := findings_file('over', t.head, []string{len: 26, init: finding('CONFIRMED', 'x.v', '${index + 3}', 'number ${index}')})
t.start('--post', '--findings', over, 'o/r#7')
over_sent := t.posted() or { map[string]json2.Any{} }
t.check('a confirmed finding over the 25 is listed in the summary', text_at(over_sent, 'body').contains('**[CONFIRMED]** `x.v:28` — number 25')
	&& text_at(over_sent, 'body').contains('25 confirmed on lines, 1 confirmed elsewhere')
	&& !text_at(over_sent, 'body').contains('— number 24'), text_at(over_sent, 'body'))
t.check('confirmed findings keep their place within the 25', lines_sent.len == 25 && lines_sent[..3] == [
	'4',
	'92',
	'4',
]
	&& text_at(lot2, 'body').contains('over the limit of 25 comments: 7'), '${lines_sent} ${text_at(lot2, 'body')}')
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
// Two findings on lines of the same text, then the same two lines one further down.
mut f_found := [][]string{}
for top in ['', '+a\n'] {
	first_line := if top == '' { 1 } else { 2 }
	twin_file := findings_file('twin${first_line}', t.head, [
		finding('CONFIRMED', 'main.c', '${first_line}', 'b is wrong'),
		finding('CONFIRMED', 'main.c', '${first_line + 1}', 'b is wrong'),
	])
	t.answers([file_entry('main.c', 'added', '@@ -0,0 +1,${first_line + 1} @@\n${top}+b\n+b')])
	f_found << marks_of(t.start('--findings', twin_file, 'o/r#7').output)
}
t.check('two findings on lines of the same text get two marks', f_found[0].len == 2
	&& f_found[0][0] != f_found[0][1], '${f_found[0]}')
t.check('a finding whose line moved keeps its mark', f_found[0] == f_found[1], '${f_found}')
// The count must see a folder that is left, and not one of a process whose id only starts the
// same: one of each is made.
planted := os.join_path(os.temp_dir(), 'pr_comments_${t.pids.last()}_planted_by_the_test')
longer := os.join_path(os.temp_dir(), 'pr_comments_${t.pids.last()}0_planted_by_the_test')
os.mkdir(planted) or { panic(err) }
os.mkdir(longer) or { panic(err) }
counted := t.leftovers()
os.rmdir(planted) or { panic(err) }
os.rmdir(longer) or { panic(err) }
t.check('a folder left by a run would be counted, and no other', counted == 1, '${counted}')
left_behind := t.leftovers()
t.check('no private folder is left', left_behind == 0, '${left_behind} left in ${os.temp_dir()}')
os.chdir(repo) or {}
os.rmdir_all(t.work) or {}
println('=== pr_comments: ${t.n - t.bad} passed, ${t.bad} failed ===')
exit(if t.bad > 0 { 1 } else { 0 })
