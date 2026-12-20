#!/usr/bin/env -S v

// pr_comments runs the detectors of detectors/ on a GitHub pull request and shows the review they
// give: comments on lines the pull request added, and a summary. With --post it posts that review.
//
// Usage: v run tools/pr_comments.vsh [--post] <owner/repo#number | link to the pull request>
//
// Without --post nothing is sent: the review is printed. It needs `gh`, logged in, and `git`.
//
// What is posted is one review with the event COMMENT, which neither approves nor asks for
// changes. At most 25 comments go on lines; the summary counts the rest. Only the detectors in
// `inline` comment on a line. The rows of the others are counted in the summary, since a row is a
// place to look at and most of theirs were no defect on the pull requests they were tried on.
// Text of the pull request is always shown as code, so that a name in it pings nobody.
//
// Nothing is posted when
//   - no detector of `inline` has a new row: the output still has the counts;
//   - no changed file is one the detectors read;
//   - the pull request is closed, or gets a new commit while the detectors run.
// A comment this account already left on the pull request is not posted again: each one ends in a
// hidden mark made of the detector, the file and the text of the line.
//
// The merge base and the head are fetched, one commit each, into a new private folder that is
// removed at the end. Nothing is checked out and nothing of the pull request is run: the runner
// reads the files from the commits (its --at). The runner is built for each run, because on
// Windows two runs of `v run detectors/run_detectors.v` at once write the same program file.
//
// A run stopped with Ctrl-C leaves its private folder, pr_comments_*, in the temp folder.
//
// Exit: 0 the review was printed or posted, or there was nothing to post; 1 something failed, and
// nothing was posted unless GitHub took the review and its answer was lost (a second run shows
// that); 2 wrong arguments.
import os
import time
import crypto.rand
import crypto.sha256
import encoding.utf8
import regex.pcre
import x.json2

const detectors_dir = os.real_path(os.join_path(@DIR, '..', 'detectors'))
const is_windows = os.user_os() == 'windows'
const most_inline = 25
const longest_row = 300
const mark_start = '<!-- review-tools pr_comments '

// inline: the detectors that comment on a line. The user chose the list from the rows that all
// detectors gave on 200 pull requests of four V repositories (2026-12-19): the 11 rows of this
// shape were all mistakes in the code, and no other detector came near that.
const inline = {
	'detect_misplaced_doc_comment': Kind{
		rows: r'^`[^`]+`: its comment block starts `// [a-z][a-z0-9]*(_[a-z0-9]+)+ '
		why:  'This doc comment starts with another name than the function below it. It may belong to another function, or the name is an old one.'
	}
}

// Kind: which rows of a detector become comments, as a pattern for regex.pcre, and the sentence
// above the row. The other rows of the detector are counted only.
struct Kind {
	rows string
	why  string
}

// Pr is the pull request and the commits the run is about.
struct Pr {
	repo   string
	number int
mut:
	open  bool
	title string
	base  string
	head  string
}

// Row is one line a detector printed about line `line` of `file`; 0 when it names no line.
struct Row {
	detector string
	file     string
	line     int
	text     string
}

// Comment is one review comment; `mark` is what a later run knows it by.
struct Comment {
	path string
	line int
	body string
	mark string
}

struct Ran {
	code int
	out  string
	err  string
}

// stderr_of reads the stderr of `p` to its end.
fn stderr_of(mut p os.Process) string {
	return p.stderr_slurp()
}

// stdout_of reads the stdout of `p` to its end.
fn stdout_of(mut p os.Process) string {
	return p.stdout_slurp()
}

// run starts `cmd` in `dir` and returns its exit code, stdout and stderr. After `limit` it is
// ended and the code is 124. A program that is not there gives 127.
fn run(dir string, cmd []string, limit time.Duration) Ran {
	exe := os.find_abs_path_of_executable(cmd[0]) or {
		return Ran{127, '', '${cmd[0]}: no such program'}
	}
	mut p := os.new_process(exe)
	p.set_args(cmd[1..].clone())
	p.set_work_folder(dir)
	// On Windows the programs it started are ended with it. Elsewhere it stays in the group of this
	// run, so that Ctrl-C reaches it.
	p.use_pgroup = is_windows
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
		if is_windows {
			p.signal_pgkill()
		} else {
			p.signal_kill()
		}
	}
	out := out_reader.wait()
	err := err_reader.wait()
	p.wait()
	code := if late { 124 } else { p.code }
	p.close()
	return Ran{code, out, if late { 'ended after ${limit}' } else { err }}
}

// target_of reads `owner/repo#12` or `https://github.com/owner/repo/pull/12`, the link with
// anything after the number. The number 0 is left for the caller to refuse.
fn target_of(text string) ?Pr {
	mut repo := ''
	mut number := ''
	site := 'https://github.com/'
	if text.starts_with(site) {
		parts := text[site.len..].all_before('?').all_before('#').split('/')
		if parts.len < 4 || parts[2] != 'pull' {
			return none
		}
		repo = '${parts[0]}/${parts[1]}'
		number = parts[3]
	} else {
		repo = text.all_before('#')
		number = text.all_after_first('#')
	}
	names := repo.split('/')
	if names.len != 2 || !names.all(is_name(it)) || number.len !in [1, 2, 3, 4, 5, 6, 7, 8, 9]
		|| !number.bytes().all(it.is_digit()) {
		return none
	}
	return Pr{
		repo:   repo
		number: number.int()
	}
}

// is_name says whether `s` can be the name of an account or a repository.
fn is_name(s string) bool {
	return s !in ['', '.', '..'] && s.bytes().all(it.is_alnum() || it in [`-`, `_`, `.`])
}

// api asks GitHub for `path` and returns the decoded answer.
fn api(path string) !json2.Any {
	res := run('.', ['gh', 'api', path], 2 * time.minute)
	if res.code != 0 {
		return error('GitHub gave no answer for ${path}: ${res.err.trim_space()}')
	}
	return json2.decode[json2.Any](res.out) or { error('GitHub gave no JSON for ${path}') }
}

// pages asks for every page of the list `path`.
fn pages(path string) ![]json2.Any {
	mut all := []json2.Any{}
	for page := 1; true; page++ {
		list := api('${path}?per_page=100&page=${page}')!.as_array()
		// Not `all << list`: a json2.Any can hold a list, so that adds the page as one entry.
		for entry in list {
			all << entry
		}
		if list.len < 100 {
			break
		}
	}
	return all
}

// at reads the text at the keys `keys`, one below the other; '' when one is missing or null.
fn at(value json2.Any, keys ...string) string {
	mut v := value
	for k in keys {
		v = v.as_map()[k] or { return '' }
	}
	return if v is json2.Null { '' } else { v.str() }
}

// read fills in the state, the title and the commits of `pr`.
fn (mut pr Pr) read() ! {
	answer := api('repos/${pr.repo}/pulls/${pr.number}')!
	pr.open = at(answer, 'state') == 'open'
	pr.title = at(answer, 'title')
	pr.head = at(answer, 'head', 'sha')
	tip := at(answer, 'base', 'sha')
	compared := api('repos/${pr.repo}/compare/${tip}...${pr.head}')!
	pr.base = at(compared, 'merge_base_commit', 'sha')
	for sha in [pr.head, pr.base] {
		if sha.len != 40 || !sha.bytes().all(it.is_hex_digit()) {
			return error('GitHub named no head or no merge base for ${pr.repo}#${pr.number}')
		}
	}
}

// add_lines puts the lines that `patch` adds to `file` into `added`: the text of each, under
// `<file>:<line>`. GitHub takes a comment on such a line.
fn add_lines(mut added map[string]string, file string, patch string) {
	mut n := 0
	for l in patch.split('\n') {
		if l.starts_with('@@ ') {
			n = l.all_after(' +').all_before(' ').all_before(',').int()
		} else if l.starts_with('+') {
			added['${file}:${n}'] = l[1..]
			n++
		} else if l.starts_with(' ') {
			n++
		}
	}
}

// is_read says whether the detectors read the changed file `path`. A path that could mean
// another place, or an option, to a program that gets it is left out.
fn is_read(path string) bool {
	if path.starts_with('-') || path.starts_with('/') || path.split('/').any(it in [
		'..',
		'.',
		'',
	])
		|| path.bytes().any(it < ` ` || it in [`\\`, `:`, `"`]) {
		return false
	}
	return ['.v', '.vsh', '.md', '.yml', '.yaml', '.sh'].any(path.ends_with(it))
}

// private_folder makes a new folder that only this account can use.
fn private_folder() !string {
	name := 'pr_comments_${os.getpid()}_${rand.bytes(8)!.hex()}'
	path := os.join_path(os.real_path(os.temp_dir()), name)
	os.mkdir(path, mode: 0o700)!
	return path
}

// remove_folder removes `dir` with all in it. Windows keeps a program file for a moment after the
// program ended, so it tries for 10 seconds.
fn remove_folder(dir string) ! {
	watch := time.new_stopwatch()
	for {
		os.rmdir_all(dir) or {
			if watch.elapsed() < 10 * time.second {
				time.sleep(100 * time.millisecond)
				continue
			}
			return err
		}
		return
	}
}

// fetch puts the merge base and the head of `pr` into a new repository at `dir`.
fn fetch(dir string, pr Pr) ! {
	first := run(dir, ['git', 'init', '-q', '.'], time.minute)
	if first.code != 0 {
		return error('git init: ${first.err.trim_space()}')
	}
	res := run(dir, ['git', '-c', 'credential.https://github.com.helper=', '-c',
		'credential.https://github.com.helper=!gh auth git-credential', 'fetch', '-q', '--no-tags',
		'--depth', '1', 'https://github.com/${pr.repo}', pr.base, pr.head], 15 * time.minute)
	if res.code != 0 {
		return error('git fetch: ${res.err.trim_space()}')
	}
}

// build_runner builds the detector runner to `exe`.
fn build_runner(exe string) ! {
	vexe := if os.getenv('DETECT_V') != '' { os.getenv('DETECT_V') } else { @VEXE }
	source := os.join_path(detectors_dir, 'run_detectors.v')
	res := run(detectors_dir, [vexe, '-o', exe, source], 10 * time.minute)
	if res.code != 0 || !os.is_file(exe) {
		return error('cannot build ${source}: ${res.out}${res.err}')
	}
}

// Found is what the runner reported: the rows, and the lines that name a detector with no verdict
// or a file it did not find.
struct Found {
mut:
	rows       []Row
	no_verdict []string
}

// detect runs the detectors on `files` of the head of `pr`. The files go in groups, because
// Windows takes 32767 characters in one command.
fn detect(exe string, dir string, pr Pr, files []string) !Found {
	mut found := Found{}
	mut group := []string{}
	mut size := 0
	for i, f in files {
		group << f
		size += f.len + 3
		if i + 1 < files.len && size + files[i + 1].len < 20000 {
			continue
		}
		mut cmd := [exe, '--base', pr.base, '--at', pr.head]
		cmd << group
		res := run(dir, cmd, 6 * time.hour)
		rows, summary := rows_of(res.out)
		found.no_verdict << res.out.split_into_lines().filter(it.starts_with('--- skipped: ')).map(it['--- '.len..])
		if summary == '' || res.code !in [0, 1, 2] {
			return error('the detectors did not finish: ${res.err.trim_space()}')
		}
		found.rows << rows
		if res.code == 2 {
			found.no_verdict << summary
		}
		group = []string{}
		size = 0
	}
	return found
}

// rows_of reads the rows of flagged detectors, and the summary line, from the runner's output.
// The lines a detector printed all start with `         | `, so a line of the pull request that
// looks like one of the runner's own is not taken for one.
fn rows_of(out string) ([]Row, string) {
	mut rows := []Row{}
	mut file := ''
	mut detector := ''
	mut summary := ''
	for l in out.split_into_lines() {
		if l.starts_with('--- target: ') {
			file = l.all_after_first('--- target: ')
			detector = ''
		} else if l.starts_with('  [FLAG] ') {
			detector = l.all_after_first('] ').all_before('.v ')
		} else if l.starts_with('  [') {
			detector = ''
		} else if l.starts_with('=== summary: ') {
			summary = l.trim('= ')
		} else if l.starts_with('         |   line ') && detector != '' {
			rest := l.all_after_first('|   line ')
			number := rest.all_before(': ')
			if number.len in [1, 2, 3, 4, 5, 6, 7] && number.bytes().all(it.is_digit()) {
				rows << Row{detector, file, number.int(), rest.all_after_first(': ')}
			}
		}
	}
	return rows, summary
}

// plain makes one line of `text` that is safe to print: bytes that are no UTF-8, control characters
// and marks that turn the reading direction become `?`, and a long text is cut.
fn plain(text string) string {
	mut clean := text.replace('\t', ' ').trim_space()
	if !utf8.validate_str(clean) {
		clean = clean.bytes().map(if it < 128 { it } else { `?` }).bytestr()
	}
	mut runes := clean.runes().map(if it < ` ` || (it >= 127 && it < 160)
		|| (it >= 0x202a && it <= 0x202e) || (it >= 0x2066 && it <= 0x2069) {
		`?`
	} else {
		it
	})
	if runes.len > longest_row {
		runes = runes[..longest_row].clone()
		runes << `…`
	}
	return runes.string()
}

// as_code shows `text` as a code block that no text in it can end.
fn as_code(text string) string {
	clean := plain(text)
	mut fence := '```'
	for clean.contains(fence) {
		fence += '`'
	}
	return '${fence}text\n${clean}\n${fence}'
}

// is_inline says whether the row `r` becomes a comment on its line.
fn is_inline(r Row) bool {
	kind := inline[r.detector] or { return false }
	re := pcre.compile(kind.rows) or { panic(err) }
	re.find(r.text) or { return false }
	return true
}

// comments_of makes the comments from the rows of the `inline` detectors on added lines.
fn comments_of(rows []Row, added map[string]string) []Comment {
	mut comments := []Comment{}
	mut seen := map[string]int{}
	for r in rows {
		source := added['${r.file}:${r.line}'] or { continue }
		if !is_inline(r) {
			continue
		}
		// The line number is not part of the mark: it moves when lines are added above. The
		// same line twice in a file gets two marks by the count.
		what := '${r.detector}\n${r.file}\n${source.trim_space()}'
		seen[what]++
		mark := sha256.sum('${what}\n${seen[what]}'.bytes()).hex()[..24]
		comments << Comment{
			path: r.file
			line: r.line
			mark: mark
			body: '${inline[r.detector].why}\n\n${as_code(r.text)}\n\n<sub>`${r.detector}`, a pattern check: it finds a place to look at, and no person has looked at this one.</sub>\n${mark_start}${mark} -->'
		}
	}
	return comments
}

// marks_left gives the marks of the comments this account already left on `pr`. A mark in a
// comment of another account counts for nothing: anyone could write one to hide a row.
fn marks_left(pr Pr) !map[string]bool {
	me := at(api('user')!, 'login')
	if me == '' {
		return error('GitHub did not say which account gh is logged in to')
	}
	mut marks := map[string]bool{}
	for c in pages('repos/${pr.repo}/pulls/${pr.number}/comments')! {
		body := at(c, 'body')
		if at(c, 'user', 'login') == me && body.contains(mark_start) {
			marks[body.all_after_last(mark_start).all_before(' ')] = true
		}
	}
	return marks
}

// summary_of writes the text above the comments: what ran, and what is only counted.
fn summary_of(pr Pr, posted int, left int, known int, rows []Row, added map[string]string, unread int, no_patch int, no_verdict []string) string {
	mut b := [
		'Pattern checks for V code ran on `${pr.head[..10]}`. They find places to look at, not proven defects.',
		'',
		'- Comments on lines: ${posted}',
	]
	if left > 0 {
		b << '- Not shown, over the limit of ${most_inline} comments: ${left}'
	}
	if known > 0 {
		b << '- Already commented on earlier: ${known}'
	}
	mut counts := map[string]int{}
	for r in rows {
		if '${r.file}:${r.line}' in added && !is_inline(r) {
			counts[r.detector]++
		}
	}
	mut names := counts.keys()
	names.sort()
	if names.len > 0 {
		b << '- Counted only, on added lines: ' + names.map('`${it}` ${counts[it]}').join(', ')
	}
	if no_patch > 0 {
		b << '- Files left out because GitHub shows no diff for them: ${no_patch}'
	}
	if unread > 0 {
		b << '- Files these checks do not read: ${unread}'
	}
	for s in no_verdict {
		b << '- Some checks gave no result:\n\n${as_code(s)}\n'
	}
	return b.join('\n')
}

// review_json is the request body for GitHub.
fn review_json(pr Pr, body string, comments []Comment) string {
	mut list := []json2.Any{}
	for c in comments {
		list << json2.Any({
			'path': json2.Any(c.path)
			'line': json2.Any(c.line)
			'side': json2.Any('RIGHT')
			'body': json2.Any(c.body)
		})
	}
	return json2.encode({
		'commit_id': json2.Any(pr.head)
		'event':     json2.Any('COMMENT')
		'body':      json2.Any(body)
		'comments':  json2.Any(list)
	})
}

// review does the whole run in the private folder `dir`.
fn review(target Pr, post bool, dir string) ! {
	mut pr := target
	pr.read()!
	println('${pr.repo}#${pr.number}: ${plain(pr.title)}')
	if post && !pr.open {
		return error('the pull request is not open, so nothing is posted')
	}
	mut added := map[string]string{}
	mut files := []string{}
	mut unread := 0
	mut no_patch := 0
	for f in pages('repos/${pr.repo}/pulls/${pr.number}/files')! {
		name := at(f, 'filename')
		if at(f, 'status') == 'removed' {
			continue
		}
		if !is_read(name) {
			unread++
			continue
		}
		patch := at(f, 'patch')
		if patch == '' {
			// Only renamed, or too big for GitHub to show.
			if at(f, 'changes') != '0' {
				no_patch++
			}
			continue
		}
		add_lines(mut added, name, patch)
		files << name
	}
	if files.len == 0 {
		println('nothing to check: no changed file is one the detectors read (${unread} of another kind, ${no_patch} without a diff)')
		return
	}
	println('fetching two commits, then checking ${files.len} files')
	repo := os.join_path(dir, 'repo')
	os.mkdir(repo)!
	fetch(repo, pr)!
	exe := os.join_path(dir, 'run_detectors' + if is_windows { '.exe' } else { '' })
	build_runner(exe)!
	found := detect(exe, repo, pr, files)!
	all := comments_of(found.rows, added)
	marks := marks_left(pr)!
	fresh := all.filter(it.mark !in marks)
	shown := fresh[..int_min(fresh.len, most_inline)].clone()
	body := summary_of(pr, shown.len, fresh.len - shown.len, all.len - fresh.len, found.rows,
		added, unread, no_patch, found.no_verdict)
	println('\n----- summary -----\n${body}')
	for c in shown {
		println('\n----- ${c.path}:${c.line} -----\n${c.body}')
	}
	println('')
	if shown.len == 0 {
		println('no new comment for a line, so there is nothing to post')
		return
	}
	if !post {
		println('preview: nothing was posted (--post posts this review)')
		return
	}
	now := api('repos/${pr.repo}/pulls/${pr.number}')!
	if at(now, 'head', 'sha') != pr.head || at(now, 'state') != 'open' {
		return error('the pull request changed while the detectors ran, so nothing was posted: run it again')
	}
	request := os.join_path(dir, 'review.json')
	os.write_file(request, review_json(pr, body, shown))!
	res := run(dir, ['gh', 'api', '-X', 'POST', 'repos/${pr.repo}/pulls/${pr.number}/reviews',
		'--input', request], 2 * time.minute)
	if res.code != 0 {
		return error('GitHub did not take the review: ${res.out.trim_space()} ${res.err.trim_space()}')
	}
	posted := at(json2.decode[json2.Any](res.out) or { json2.Any('') }, 'html_url')
	println('posted ${shown.len} comments: ${posted}')
}

mut post := false
mut targets := []string{}
for a in os.args[1..] {
	if a == '--post' {
		post = true
	} else {
		targets << a
	}
}
pr := target_of(targets[0] or { '' }) or { Pr{} }
if targets.len != 1 || pr.number == 0 {
	eprintln('usage: v run tools/pr_comments.vsh [--post] <owner/repo#number | https://github.com/owner/repo/pull/number>')
	exit(2)
}
// These would point git at another repository than the private one.
for name in ['GIT_DIR', 'GIT_WORK_TREE', 'GIT_INDEX_FILE', 'GIT_OBJECT_DIRECTORY'] {
	os.unsetenv(name)
}
// With no terminal to ask on, git would wait for a password.
os.setenv('GIT_TERMINAL_PROMPT', '0', true)
work := private_folder() or {
	eprintln('pr_comments: cannot make a private folder: ${err}')
	exit(1)
}
mut failed := ''
review(pr, post, work) or { failed = err.msg() }
remove_folder(work) or { eprintln('pr_comments: could not remove ${work}: ${err}') }
if failed != '' {
	eprintln('pr_comments: ${failed}')
	exit(1)
}
