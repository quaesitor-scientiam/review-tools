#!/usr/bin/env -S v

// pr_comments runs the detectors of detectors/ on a GitHub pull request and shows the review they
// give: comments on lines the pull request added, and a summary. With --post it posts that review.
// With --findings it adds the findings of a `/vreview` review of the pull request.
// With --declarations <folder> it adds to the summary the declarations the pull request adds,
// changes and removes, with the direct callers of the changed and removed ones, as `graphify pr`
// lists them (V files only). The folder must be a clone of the pull request's repository that
// graphify has a graph of, and `graphify` must be on PATH. This is the one part of a run that
// checks the pull request out: `graphify pr` fetches it into that clone as a ref, makes two detached
// worktrees of it in graphify's cache folder (no hook runs; a link is checked out as a plain file)
// and reads their .v files, which it parses and does not run. When the section cannot be made, the
// summary says why in words of this tool (never graphify's own, which hold paths of this machine)
// and the review goes on. The section alone is no reason to post: a review is posted only when it
// has a comment on a line.
//
// Usage: v run tools/pr_comments.vsh [--post] [--findings <file>] [--declarations <folder>]
//        <owner/repo#number | link>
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
//   - there is no new comment for a line, from a detector of `inline` or from a confirmed finding:
//     the output still has the summary;
//   - no changed file is one the detectors read, and there are no findings;
//   - the pull request is closed, or gets a new commit while the detectors run.
// A comment this account already left on the pull request is not posted again: each one ends in a
// hidden mark made of the detector, the file and the text of the line.
//
// The merge base and the head are fetched, one commit each, into a new private folder that is
// removed at the end. Nothing is checked out and nothing of the pull request is run: the runner
// reads the files from the commits (its --at). The runner is built for each run, because on
// Windows two runs of `v run detectors/run_detectors.v` at once write the same program file.
//
// The findings file is JSON that `/vreview` writes: `repo` (owner/name), `number`, `head` (the
// commit it reviewed) and `findings`, a list of `verdict` (CONFIRMED or PLAUSIBLE), `path`, `line`
// (0 for none), `summary` and `scenario`. A file for another pull request or another head commit,
// or with an entry that is not so, stops the run. A confirmed finding on a line GitHub shows in the
// diff (added, or unchanged around a change) becomes a comment there, ahead of the detectors'
// comments; the others are listed in the summary. Of the text of a finding, plain words and numbers
// are shown as text and all else as code, so that nothing in it is a mention, a link or HTML. The
// hidden mark of a finding is made of its verdict, its file and the text of its line, so a rerun
// that words it otherwise does not post it again.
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
const longest_prose = 1000
const verdicts = ['CONFIRMED', 'PLAUSIBLE']
const mark_start = '<!-- review-tools pr_comments '
const graphify_limit = 10 * time.minute
const most_report_lines = 60
const most_indent = 8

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

// Comment is one review comment; `mark` is what a later run knows it by. `finding` is the text of
// the finding it comes from, '' for a detector's comment.
struct Comment {
	path    string
	line    int
	body    string
	mark    string
	finding string
}

// Finding is one finding of a `/vreview` review; `line` is 0 when it names no line.
struct Finding {
	verdict  string
	path     string
	line     int
	summary  string
	scenario string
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

// add_lines puts the lines that `patch` adds to `file` into `added`, and those it adds or shows
// unchanged around a change into `shown`: the text of each, under `<file>:<line>`. GitHub takes a
// comment on a line of `shown`; the detectors' comments go on lines of `added` only.
fn add_lines(mut added map[string]string, mut shown map[string]string, file string, patch string) {
	mut n := 0
	for l in patch.split('\n') {
		if l.starts_with('@@ ') {
			n = l.all_after(' +').all_before(' ').all_before(',').int()
		} else if l.starts_with('+') {
			added['${file}:${n}'] = l[1..]
			shown['${file}:${n}'] = l[1..]
			n++
		} else if l.starts_with(' ') {
			shown['${file}:${n}'] = l[1..]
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
// and marks that turn the reading direction become `?`, and a text longer than `longest_row` is cut.
fn plain(text string) string {
	return plain_cut(text, longest_row)
}

// plain_cut is `plain` with a limit of `most` characters.
fn plain_cut(text string, most int) string {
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
	if runes.len > most {
		runes = runes[..most].clone()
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

// code_span shows `text` as inline code that no backtick in it can end.
fn code_span(text string) string {
	mut fence := '`'
	for text.contains(fence) {
		fence += '`'
	}
	pad := if text.starts_with('`') || text.ends_with('`') { ' ' } else { '' }
	return '${fence}${pad}${text}${pad}${fence}'
}

// is_prose says whether `part` is a plain word or number, with the punctuation around one. It names
// what is safe, not what GitHub makes a mention, a link or HTML of: that list has forms its
// documentation does not name, such as `owner/repo/issues/1` (seen in its renderer, 2026-12-20).
// Seven or more hexadecimal digits in a row are not prose: `4404478` and `eeeeedb` became links to
// commits of vlang/v there, and six digits did not.
fn is_prose(part string) bool {
	core := part.trim_left('("\'').trim_right('.,;:!?)"\'')
	mut hex := 0
	for b in core.bytes() {
		hex = if b.is_hex_digit() { hex + 1 } else { 0 }
		if hex == 7 {
			return false
		}
	}
	return core.bytes().all(it.is_digit())
		|| core.runes().all(it >= 0xa0 || it == `-` || it == `'` || (it < 128 && u8(it).is_letter()))
}

// quiet makes a line from `text` that mentions nobody, links nothing and holds no HTML. The text is
// made plain and taken in pieces, which end at a space outside a code span. A piece stays as it is
// when all of it outside its own code spans is prose; any other piece is put in code whole.
fn quiet(text string) string {
	clean := plain_cut(text, longest_prose)
	mut out := []string{}
	mut piece := ''
	mut part := ''
	mut ok := true
	mut i := 0
	for i < clean.len {
		if clean[i] == ` ` {
			out << if ok && is_prose(part) { piece } else { code_span(piece) }
			piece = ''
			part = ''
			ok = true
			i++
			continue
		}
		mut j := i
		for j < clean.len && clean[j] == `\`` {
			j++
		}
		if j == i {
			piece += clean[i..i + 1]
			part += clean[i..i + 1]
			i++
			continue
		}
		fence := clean[i..j]
		end := clean.index_after(fence, j) or { -1 }
		// A run of backticks with no run of the same length after it opens no code span.
		if end < 0 || (end + fence.len < clean.len && clean[end + fence.len] == `\``) {
			piece += fence
			part += fence
			i = j
			continue
		}
		ok = ok && is_prose(part)
		part = ''
		piece += clean[i..end + fence.len]
		i = end + fence.len
	}
	out << if ok && is_prose(part) { piece } else { code_span(piece) }
	return out.join(' ')
}

// findings_of reads the findings file `path` for `pr`, whose head is known. It refuses a file for
// another pull request or another head, and one with an entry it cannot take as it is.
fn findings_of(path string, pr Pr) ![]Finding {
	text := os.read_file(path) or { return error('cannot read the findings file ${path}: ${err}') }
	doc := json2.decode[json2.Any](text) or { return error('the findings file ${path} is no JSON') }
	if at(doc, 'repo') != pr.repo || at(doc, 'number') != pr.number.str() {
		return error('the findings file ${path} is for ${plain(at(doc, 'repo'))}#${plain(at(doc, 'number'))}, not ${pr.repo}#${pr.number}')
	}
	if at(doc, 'head') != pr.head {
		return error('the findings file ${path} is for commit ${plain(at(doc, 'head'))}, and the head of the pull request is ${pr.head}: review it again')
	}
	list := (doc.as_map()['findings'] or { return error('the findings file ${path} has no findings list') }).as_array()
	mut found := []Finding{}
	for i, entry in list {
		line := at(entry, 'line')
		f := Finding{
			verdict:  at(entry, 'verdict')
			path:     at(entry, 'path')
			line:     line.int()
			summary:  at(entry, 'summary').trim_space()
			scenario: at(entry, 'scenario').trim_space()
		}
		if f.verdict !in verdicts || f.path.trim_space() == '' || f.summary == ''
			|| line.len !in [1, 2, 3, 4, 5, 6, 7] || !line.bytes().all(it.is_digit()) {
			return error('entry ${i + 1} of the findings file ${path} needs a verdict of ${verdicts.join(' or ')}, a path, a line number and a summary')
		}
		found << f
	}
	return found
}

// place_of names the place of `f` as inline code: its file, and its line when it names one.
fn place_of(f Finding) string {
	// A file name may hold line breaks, which would end the code span.
	return code_span(plain(if f.line > 0 { '${f.path}:${f.line}' } else { f.path }))
}

// finding_text is the text of `f` in a comment or in the summary.
fn finding_text(f Finding) string {
	mut b := '**[${f.verdict}]** ${place_of(f)} — ${quiet(f.summary)}'
	if f.scenario != '' {
		b += '\n> Scenario: ${quiet(f.scenario)}'
	}
	return b
}

// finding_comments makes the comments of the confirmed findings on lines GitHub shows, and gives
// the other findings too.
fn finding_comments(findings []Finding, shown map[string]string, head string) ([]Comment, []Finding) {
	mut comments := []Comment{}
	mut rest := []Finding{}
	mut seen := map[string]int{}
	for f in findings {
		source := shown['${f.path}:${f.line}'] or { '' }
		if f.verdict != 'CONFIRMED' || f.line == 0 || '${f.path}:${f.line}' !in shown {
			rest << f
			continue
		}
		// Not the summary: a second review words the same finding otherwise.
		what := 'vreview\n${f.verdict}\n${f.path}\n${source.trim_space()}'
		seen[what]++
		mark := sha256.sum('${what}\n${seen[what]}'.bytes()).hex()[..24]
		comments << Comment{
			path:    f.path
			line:    f.line
			mark:    mark
			finding: finding_text(f)
			body:    '${finding_text(f)}\n\n<sub>From a `/vreview` review of `${head[..10]}` by an AI model: check it before acting on it.</sub>\n${mark_start}${mark} -->'
		}
	}
	return comments, rest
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

// Review is what the findings of `/vreview` add: all of them, how many became comments on lines,
// and those the summary lists.
struct Review {
	findings []Finding
	on_lines int
	rest     []string
}

// summary_of writes the text above the comments: what ran, what is only counted, and the findings
// of `/vreview` that are not comments on a line.
// `declarations` is the section of `graphify pr`, or the line saying it was not made; '' when it
// was not asked for.
fn summary_of(pr Pr, checked bool, rv Review, posted int, left int, known int, rows []Row, added map[string]string, unread int, no_patch int, no_verdict []string, declarations string) string {
	mut b := []string{}
	if checked {
		b << 'Pattern checks for V code ran on `${pr.head[..10]}`. They find places to look at, not proven defects.'
	}
	if rv.findings.len > 0 {
		plausible := rv.findings.filter(it.verdict == 'PLAUSIBLE').len
		b << 'A `/vreview` review of `${pr.head[..10]}` by an AI model: ${rv.on_lines} confirmed on lines, ${rv.findings.len - plausible - rv.on_lines} confirmed elsewhere, ${plausible} plausible. Check each before acting on it.'
	}
	b << ['', '- Comments on lines: ${posted}']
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
	if rv.rest.len > 0 {
		b << ['', 'Findings not on a line:', '']
		b << rv.rest.map('- ' + it.replace('\n', '\n  '))
	}
	if declarations != '' {
		b << ['', declarations]
	}
	return b.join('\n')
}

// repo_of_remote reads the address of a GitHub remote in the forms git writes it (`https://`,
// `ssh://git@` and `git@github.com:`, with or without `.git`) and gives `owner/name`; none for any
// other address, one with a user name in an https address included.
fn repo_of_remote(url string) ?string {
	mut rest := ''
	for start in ['https://github.com/', 'http://github.com/', 'ssh://git@github.com/',
		'git@github.com:'] {
		if url.starts_with(start) {
			rest = url[start.len..].trim_right('/')
			break
		}
	}
	if rest.ends_with('.git') {
		rest = rest[..rest.len - 4]
	}
	names := rest.split('/')
	if names.len != 2 || !names.all(is_name(it)) {
		return none
	}
	return rest
}

// report_of takes the report out of the output of `graphify pr` for `pr`: the lines after the
// first blank line, which follow the line naming the pull request and its two commits and the two
// folders of the machine. The error is the reason, in words of this tool, that there is no report:
// the output is of another pull request or of another commit than the head reviewed, or is not in
// the shape read.
fn report_of(out string, pr Pr) ![]string {
	unread := error("graphify's report could not be read")
	lines := out.split_into_lines()
	if lines.len == 0 || !lines[0].starts_with('pull request ') {
		return unread
	}
	number := lines[0]['pull request '.len..].all_before(': ')
	commits := lines[0].all_after(': ').split('..')
	if commits.len != 2 || commits[1].len != 10 || !commits[1].bytes().all(it.is_hex_digit())
		|| number == '' || !number.bytes().all(it.is_digit()) {
		return unread
	}
	if number != pr.number.str() || !pr.head.starts_with(commits[1]) {
		return error("graphify's report is not of this pull request at this commit")
	}
	blank := lines.index('')
	if blank < 1 {
		return unread
	}
	mut report := lines[blank + 1..].clone()
	for report.len > 0 && report.last().trim_space() == '' {
		report.delete_last()
	}
	if report.len == 0 {
		return unread
	}
	return report
}

// declarations_block shows the lines of a report as one code block that no line of them can end,
// each line made plain with its indentation (at most `most_indent` spaces) kept, and the lines
// after the first `most_report_lines` counted.
fn declarations_block(report []string) string {
	shown := report[..int_min(report.len, most_report_lines)]
	body := shown.map(' '.repeat(int_min(it.len - it.trim_left(' ').len, most_indent)) + plain(it)).join('\n')
	mut fence := '```'
	for body.contains(fence) {
		fence += '`'
	}
	more := if report.len > shown.len {
		'\n\n… and ${report.len - shown.len} more lines'
	} else {
		''
	}
	return '${fence}text\n${body}\n${fence}${more}'
}

// declarations_of asks `graphify pr` for what pull request `pr` changes, in `folder`. It gives the
// section's code block, or '' and the reason it was not made: graphify is not on PATH, the folder
// is no clone of the pull request's repository, graphify fails or runs too long, or its report is
// not of this pull request at the head reviewed. A reason never holds a path or a word of graphify's
// own; what it said goes to stderr, for the person at this terminal.
fn declarations_of(pr Pr, folder string) (string, string) {
	not_clone := 'the folder named is not a clone of ${pr.repo}'
	if !os.is_dir(folder) {
		return '', not_clone
	}
	asked := run(folder, ['git', 'config', '--get', 'remote.origin.url'], time.minute)
	named := repo_of_remote(asked.out.trim_space()) or { '' }
	if named.to_lower() != pr.repo.to_lower() {
		return '', not_clone
	}
	os.find_abs_path_of_executable('graphify') or { return '', 'graphify is not on the PATH' }
	res := run(folder, ['graphify', 'pr', '${pr.number}'], graphify_limit)
	if res.code == 124 {
		return '', 'graphify ended after 10 minutes'
	}
	if res.code != 0 {
		eprintln('graphify said: ${plain(res.err)} ${plain(res.out)}')
		return '', 'graphify failed (exit ${res.code})'
	}
	report := report_of(res.out, pr) or { return '', err.msg() }
	return declarations_block(report), ''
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

// review does the whole run in the private folder `dir`, with the findings of `findings_file` when
// it is not '', and the declarations of `graphify pr` from the clone `declarations_folder` when
// that is not ''.
fn review(target Pr, post bool, findings_file string, declarations_folder string, dir string) ! {
	mut pr := target
	pr.read()!
	println('${pr.repo}#${pr.number}: ${plain(pr.title)}')
	if post && !pr.open {
		return error('the pull request is not open, so nothing is posted')
	}
	findings := if findings_file == '' { []Finding{} } else { findings_of(findings_file, pr)! }
	mut added := map[string]string{}
	mut shown := map[string]string{}
	mut files := []string{}
	mut unread := 0
	mut no_patch := 0
	for f in pages('repos/${pr.repo}/pulls/${pr.number}/files')! {
		name := at(f, 'filename')
		if at(f, 'status') == 'removed' {
			continue
		}
		patch := at(f, 'patch')
		read := is_read(name)
		if !read {
			unread++
		} else if patch == '' && at(f, 'changes') != '0' {
			// Only renamed, or too big for GitHub to show.
			no_patch++
		}
		if patch == '' {
			continue
		}
		// The lines of a file the detectors do not read can still take a finding.
		add_lines(mut added, mut shown, name, patch)
		if read {
			files << name
		}
	}
	if files.len == 0 && findings.len == 0 {
		println('nothing to check: no changed file is one the detectors read (${unread} of another kind, ${no_patch} without a diff)')
		return
	}
	mut found := Found{}
	if files.len > 0 {
		println('fetching two commits, then checking ${files.len} files')
		repo := os.join_path(dir, 'repo')
		os.mkdir(repo)!
		fetch(repo, pr)!
		exe := os.join_path(dir, 'run_detectors' + if is_windows { '.exe' } else { '' })
		build_runner(exe)!
		found = detect(exe, repo, pr, files)!
	}
	from_findings, rest := finding_comments(findings, shown, pr.head)
	mut all := from_findings.clone()
	all << comments_of(found.rows, added)
	marks := marks_left(pr)!
	fresh := all.filter(it.mark !in marks)
	chosen := fresh[..int_min(fresh.len, most_inline)].clone()
	// A confirmed finding over the limit is listed with the others, not only counted.
	mut listed := rest.map(finding_text(it))
	over := fresh[chosen.len..].filter(it.finding != '').map(it.finding)
	listed << over
	rv := Review{
		findings: findings
		on_lines: from_findings.len - over.len
		rest:     listed
	}
	mut declarations := ''
	if declarations_folder != '' {
		println('asking graphify what the pull request changes')
		section, why := declarations_of(pr, declarations_folder)
		declarations = if why == '' {
			'Declarations the pull request changes, as `graphify pr` lists them from a graph of its head and of its branch point (V files only; a declaration is listed when its own text differs):\n\n${section}'
		} else {
			'Declarations: not produced: ${why}.'
		}
	}
	body := summary_of(pr, files.len > 0, rv, chosen.len, fresh.len - chosen.len, all.len - fresh.len,
		found.rows, added, unread, no_patch, found.no_verdict, declarations)
	println('\n----- summary -----\n${body}')
	for c in chosen {
		println('\n----- ${c.path}:${c.line} -----\n${c.body}')
	}
	println('')
	if chosen.len == 0 {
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
	os.write_file(request, review_json(pr, body, chosen))!
	res := run(dir, ['gh', 'api', '-X', 'POST', 'repos/${pr.repo}/pulls/${pr.number}/reviews',
		'--input', request], 2 * time.minute)
	if res.code != 0 {
		return error('GitHub did not take the review: ${res.out.trim_space()} ${res.err.trim_space()}')
	}
	posted := at(json2.decode[json2.Any](res.out) or { json2.Any('') }, 'html_url')
	println('posted ${chosen.len} comments: ${posted}')
}

mut post := false
mut findings_file := ''
mut declarations_folder := ''
mut targets := []string{}
mut wrong := false
args := os.args[1..]
for i := 0; i < args.len; i++ {
	if args[i] == '--post' {
		post = true
	} else if args[i] == '--findings' {
		if i + 1 >= args.len || findings_file != '' {
			wrong = true
			break
		}
		i++
		findings_file = args[i]
	} else if args[i] == '--declarations' {
		if i + 1 >= args.len || declarations_folder != '' {
			wrong = true
			break
		}
		i++
		declarations_folder = args[i]
	} else {
		targets << args[i]
	}
}
pr := target_of(targets[0] or { '' }) or { Pr{} }
if wrong || targets.len != 1 || pr.number == 0 {
	eprintln('usage: v run tools/pr_comments.vsh [--post] [--findings <file>] [--declarations <folder>] <owner/repo#number | https://github.com/owner/repo/pull/number>')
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
review(pr, post, findings_file, declarations_folder, work) or { failed = err.msg() }
remove_folder(work) or { eprintln('pr_comments: could not remove ${work}: ${err}') }
if failed != '' {
	eprintln('pr_comments: ${failed}')
	exit(1)
}
