#!/usr/bin/env -S v

// check_reference: mechanical checks that a review-tools change kept the reference page and both
// copies of the miss corpus in step. CONTRIBUTING.md describes the full recipe; this script
// checks the parts a script can see.
//
// Usage: v hooks/check_reference.vsh <checkout> [rev]
//   <checkout>  a checkout of the review-tools repo (main clone or worktree)
//   [rev]       the rev being committed, if known (from a "vreview: rev N" commit message); the
//               newest rev named in a SKILL.md is used too
//
// Prints one problem per line on stdout and exits 1 when anything is wrong, else exits 0. A
// checkout with no reference page has nothing to check: exit 0. A missing checkout argument
// prints the usage on stderr and exits 1.
//
// Started by the commit gate (require_code_review.v) before a commit or push in the repo, as the
// program hooks/build_trace.vsh builds from this file; runnable by hand before committing. It
// needs git, and says so when there is none; the JavaScript parse checks and the <div> count run
// when node is on PATH, and a node that ends with a failure is a problem. A diff is read as git
// compares the files: no colour, diff program, textconv or binary attribute applies to it.
//
// A line that the change adds to a skill may have at most 100 characters (rev 164); lines
// already longer are left as they are.
//
// A rev is compared as a decimal number and looked up on the page as it is written. A rev of
// more than nine digits, on the page or in a SKILL.md, is a problem, and so is a [rev] that is
// not a number of at most nine digits.
//
// It is the V form of hooks/check_reference.sh, which it replaced.
import os

const usage = 'usage: check_reference.vsh <checkout> [rev]'
const html_rel = 'reference/code-review-reference.html'
const md_rel = 'reference/code-review-misses.md'
const js_rel = 'reference/code-review-misses-data.js'
// An added line of a skill may have at most this many characters (rev 164).
const line_limit = 100
// The options of `git diff` that keep its output the comparison of the files' own lines.
const plain_diff = ['--no-color', '--no-ext-diff', '--no-textconv', '--text', '--inter-hunk-context=0']
const changelog_open = '<div class="changelog-body"><strong>rev '
const item_ends = ['</strong>', '</div>', '</li>', '.', "'"]
const node_program = '
    const fs = require("fs"), [js, html] = process.argv.slice(1);
    try { const r = new Function(fs.readFileSync(js, "utf8") + ";return MISS_ROWS")();
          if (!Array.isArray(r)) throw new Error("MISS_ROWS is not an array"); }
    catch (e) { console.log("- " + js + " does not parse: " + e.message); }
    const h = fs.readFileSync(html, "utf8");
    for (const m of h.matchAll(/<script>([\\s\\S]*?)<\\/script>/g)) {
      try { new Function(m[1]); } catch (e) { console.log("- page script does not parse: " + e.message); }
    }
    const o = (h.match(/<div[\\s>]/g) || []).length, c = (h.match(/<\\/div>/g) || []).length;
    if (o !== c) console.log("- page has " + o + " <div> and " + c + " </div>");
  '

// stderr_of reads the stderr of `p` to its end.
fn stderr_of(mut p os.Process) string {
	return p.stderr_slurp()
}

// run starts the program at `exe` with `args` and returns its exit code, its stdout and its
// stderr, the two read at once.
fn run(exe string, args []string) (int, string, string) {
	mut p := os.new_process(exe)
	p.set_args(args)
	p.set_redirect_stdio()
	p.run()
	reader := spawn stderr_of(mut p)
	text := p.stdout_slurp()
	errors := reader.wait()
	p.wait()
	code := p.code
	p.close()
	return code, text, errors
}

// is_trace says whether `name` is a GIT_TRACE variable as this system reads names. Windows reads
// them without regard to case, so there git_trace is one. Only ASCII letters are folded: to_upper
// also turns a dotless i into I, which Windows keeps apart.
fn is_trace(name string) bool {
	spelled := if os.user_os() == 'windows' { name.to_upper_ascii() } else { name }
	return spelled.starts_with('GIT_TRACE')
}

// git runs git in `root` under LC_ALL=C and with tracing off, since a trace writes to stderr, and
// returns its exit code, its stdout and its stderr; -1 and no words when git is not on PATH.
fn git(root string, args []string) (int, string, string) {
	exe := os.find_abs_path_of_executable('git') or { return -1, '', '' }
	os.setenv('LC_ALL', 'C', true)
	for name in os.environ().keys() {
		if is_trace(name) {
			os.unsetenv(name)
		}
	}
	// A [trace2] setting of the global or system config traces too. A variable of 0 overrides it,
	// an empty one does not.
	os.setenv('GIT_TRACE2', '0', true)
	os.setenv('GIT_TRACE2_PERF', '0', true)
	os.setenv('GIT_TRACE2_EVENT', '0', true)
	// --literal-pathspecs: a path here is a file's name, not a pattern.
	mut all := ['-C', root, '--literal-pathspecs']
	all << args
	code, text, errors := run(exe, all)
	return code, text, errors
}

// failed is the error for a git call that told nothing: the call, its exit code and its words.
fn failed(args []string, code int, errors string) IError {
	if code == -1 {
		return error('git is not on PATH')
	}
	words := errors.trim_space().replace('\n', ' ')
	return error('`git ${args.join(' ')}` ended with exit ${code}: ${words}')
}

// diff_of returns what a `git diff` with `args` prints. It exits 0 when it could compare.
fn diff_of(root string, args []string) !string {
	code, text, errors := git(root, args)
	if code != 0 {
		return failed(args, code, errors)
	}
	return text
}

// digits_at returns how many bytes of `text` from `at` on are digits, or dashes too when
// `dashes` is set.
fn digits_at(text string, at int, dashes bool) int {
	mut n := 0
	for at + n < text.len && (text[at + n].is_digit() || (dashes && text[at + n] == `-`)) {
		n++
	}
	return n
}

// first_rev returns the digits of the first `Generated DATE, rev N` in `text`, where DATE is one
// or more digits and dashes, or '' when there is none.
fn first_rev(text string) string {
	word := 'Generated '
	mut from := 0
	for from < text.len {
		found := text[from..].index(word) or { return '' }
		start := from + found
		from = start + 1
		date := start + word.len
		rest := date + digits_at(text, date, true)
		if rest == date || !text[rest..].starts_with(', rev ') {
			continue
		}
		rev := rest + ', rev '.len
		n := digits_at(text, rev, false)
		if n > 0 {
			return text[rev..rev + n]
		}
	}
	return ''
}

// revs_named returns the digits after every `rev ` in `text`, in the order they stand: '' where
// no digit follows, which is no rev and never the newer of two.
fn revs_named(text string) []string {
	word := 'rev '
	mut out := []string{}
	mut from := 0
	for from < text.len {
		found := text[from..].index(word) or { break }
		at := from + found + word.len
		n := digits_at(text, at, false)
		out << text[at..at + n]
		from = at + n
	}
	return out
}

// newer reports whether the rev `a` is to be used in place of `b`: the larger number, and of two
// spellings of one number the one that sorts last. No rev at all, '', is below every rev.
fn newer(a string, b string) bool {
	return a.int() > b.int() || (a.int() == b.int() && a > b)
}

// skill_files returns `skills/<name>/SKILL.md` for every entry of the skills folder of `root`, by
// name, whether or not that file is there: one that is not reads as empty. An entry whose name
// starts with a dot is passed over.
fn skill_files(root string) []string {
	mut names := os.ls(os.join_path(root, 'skills')) or { return []string{} }
	names.sort()
	return names.filter(!it.starts_with('.')).map('skills/${it}/SKILL.md')
}

// first_runes returns the first `n` characters of `text`.
fn first_runes(text string, n int) string {
	runes := text.runes()
	if runes.len <= n {
		return text
	}
	return runes[..n].string()
}

// is_row reports whether `line`, a line of a diff of the corpus table, is a table row that the
// diff marks with `sign`: a pipe and a space after the sign, which the separator under the header
// does not have, and not the header row.
fn is_row(line string, sign string) bool {
	return line.starts_with(sign + '| ') && !line.starts_with(sign + '| Class |')
}

// cells_of returns how many cells the table row `row` has: the pieces between its pipes, without
// the pipe that opens it, which every row has, and the one that closes it. A pipe written `\|`
// separates nothing.
fn cells_of(row string) int {
	mut line := row.replace('\\|', '')[1..].trim(' ')
	if line.ends_with('|') {
		line = line[..line.len - 1].trim_right(' ')
	}
	if line == '' {
		return 0
	}
	return line.split('|').len
}

// rev_problems returns the problems of the page text `page` for a change at rev `rev`, the rev
// as it is written.
fn rev_problems(page string, rev string) []string {
	mut out := []string{}
	page_rev := first_rev(page)
	if page_rev == '' {
		out << "page subtitle has no 'Generated DATE, rev N'"
	} else if page_rev.len > 9 {
		out << 'page subtitle says rev ${page_rev}, which is too long to be a rev'
	} else if page_rev.int() < rev.int() {
		out << "page subtitle says rev ${page_rev}; this change is rev ${rev} (set 'Generated DATE, rev ${rev}')"
	}
	if !page.contains('${changelog_open}${rev}</strong>') {
		out << "no changelog entry '${changelog_open}${rev}</strong>' (insert it before the previous rev's entry)"
	}
	if !item_ends.any(page.contains('(rev ${rev})' + it)) {
		out << "no page item marked '(rev ${rev})': an angle card check-item and angleData panel entry per new bullet, or a Phase R <li> for a process rule"
	}
	return out
}

// no_base_words are git's ways to say that `merge-base` has nothing to start from: the branch has
// no upstream commit, or `origin` has no default branch on record.
const no_base_words = ['no upstream configured for branch', 'HEAD does not point to a branch',
	'not stored as a remote-tracking branch', 'Not a valid object name @{upstream}',
	'Not a valid object name refs/remotes/origin/HEAD']

// change_base returns the commit that the change under review starts from: where the branch of
// `root` left its upstream, so that the diff holds the unpushed commits and the uncommitted change,
// staged or not, as one change. When the branch has no upstream, or git finds no such commit, it
// is the commit where the branch left the default branch of `origin`, which a clone has on record
// as refs/remotes/origin/HEAD. When git finds no such commit either (no remote of that name, or no
// record), it is `HEAD`, which leaves the uncommitted change alone. It is '' when there is nothing
// to compare: `root` is in no work tree, or its branch has no commit yet. A git call that fails is
// an error.
fn change_base(root string) !string {
	inside := ['rev-parse', '--is-inside-work-tree']
	code, text, errors := git(root, inside)
	if code == 128 && errors.contains('not a git repository') {
		return ''
	}
	if code != 0 {
		return failed(inside, code, errors)
	}
	if text.trim_space() != 'true' {
		return ''
	}
	head := ['log', '-1', '--format=%T']
	head_code, _, head_errors := git(root, head)
	if head_code == 128 && head_errors.contains('does not have any commits yet') {
		return ''
	}
	if head_code != 0 {
		return failed(head, head_code, head_errors)
	}
	for from in ['@{upstream}', 'refs/remotes/origin/HEAD'] {
		args := ['merge-base', from, 'HEAD']
		base_code, out, said := git(root, args)
		base := out.trim_space()
		if base_code == 0 && base != '' {
			return base
		}
		// Exit 1 and no word: the two have no commit in common.
		no_start := (base_code == 1 && said == '') || (base_code == 128
			&& no_base_words.any(said.contains(it)))
		if !no_start {
			return failed(args, base_code, said)
		}
	}
	return 'HEAD'
}

// corpus_problems returns the problems of the rows this change adds to the corpus: a row of the
// Markdown table that is not four cells, and a different number of rows gained by the two
// copies. The change is the one change_base describes: the unpushed commits together with the
// uncommitted change, or the uncommitted change alone where it finds no commit the branch left
// from. A git call that fails, or no git on PATH, is the problem it returns. On Windows a git
// that cannot be started ends the whole program instead, with a nonzero exit.
fn corpus_problems(root string) []string {
	mut out := []string{}
	unread := 'so the corpus rows were not compared'
	base := change_base(root) or { return ['${err.msg()}, ${unread}'] }
	if base == '' {
		return []
	}
	mut diffs := []string{}
	for file in [md_rel, js_rel] {
		mut args := ['diff']
		args << plain_diff
		args << [base, '--', file]
		diffs << diff_of(root, args) or { return ['${err.msg()}, ${unread}'] }
	}
	md_diff, js_diff := diffs[0], diffs[1]
	mut md_net := 0
	for line in md_diff.split('\n') {
		if is_row(line, '+') {
			md_net++
			n := cells_of(line[1..])
			if n != 4 {
				out << '${md_rel} row has ${n} cells: ${first_runes(line[1..], 90)} (need 4: Class | Angle | What was missed | Detector / check; escape a pipe in code as \\|)'
			}
		} else if is_row(line, '-') {
			md_net--
		}
	}
	mut js_net := 0
	for line in js_diff.split('\n') {
		if line.starts_with('+"<tr>') {
			js_net++
		} else if line.starts_with('-"<tr>') {
			js_net--
		}
	}
	if md_net != js_net {
		out << 'corpus copies disagree: ${md_rel} gains ${md_net} row(s), ${js_rel} gains ${js_net} (a new row goes in both)'
	}
	return out
}

// long_line_problems returns a problem for each line that this change adds to a skill file of
// `root` (skill_files) and that has more than `line_limit` characters, counted as characters, not
// bytes: its path and line number in the new file and its first 80 characters. A line that is
// edited is an added line; a long line left as it was is not counted. Like corpus_problems it
// reads the change change_base describes: the unpushed commits together with the uncommitted
// change, or the uncommitted change alone where it finds no commit the branch left from. It
// finds nothing in a file git does not track. A git call that fails, or no git on PATH, is the
// problem it returns; a git that cannot be started is as in corpus_problems.
fn long_line_problems(root string) []string {
	skills := skill_files(root)
	if skills.len == 0 {
		return []
	}
	unread := 'so the lines added to the skills were not measured'
	base := change_base(root) or { return ['${err.msg()}, ${unread}'] }
	if base == '' {
		return []
	}
	mut out := []string{}
	// One file at a time, so that no name is read out of a diff, where git may quote it.
	for file in skills {
		mut args := ['diff', '-U0']
		args << plain_diff
		args << [base, '--', file]
		diff := diff_of(root, args) or { return ['${err.msg()}, ${unread}'] }
		mut number := 0
		// The header runs to the first `@@`; only past it is `+` an added line.
		mut in_header := true
		for line in diff.split('\n') {
			if line.starts_with('diff --git ') {
				in_header = true
			} else if line.starts_with('@@ ') {
				in_header = false
				// `@@ -a,b +c,d @@`: the first added line is line c of the new file.
				number = line.all_after(' +').all_before(' ').all_before(',').int()
			} else if !in_header && line.starts_with('+') {
				n := line[1..].trim_right('\r').runes().len
				if n > line_limit {
					out << '${file}:${number} is ${n} characters, over the ${line_limit} an added line of a skill may have: ${first_runes(line[1..], 80)}'
				}
				number++
			}
		}
	}
	return out
}

// check returns the problem lines of the checkout at `root` for a change at rev `want_rev` ('' when
// not known), each without the `- ` it is printed with; lines that node prints come as they are.
fn check(root string, want_rev string) []string {
	mut out := []string{}
	html := root + '/' + html_rel
	page := os.read_file(html) or { '' }

	// The rev the page must be at: the highest of the rev being committed and every "rev N" a
	// SKILL.md names. A rev's skill text does not always name itself, so the commit message rev
	// is the main source.
	skills := skill_files(root)
	mut rev := ''
	for rel in skills {
		for named in revs_named(os.read_file(os.join_path(root, rel)) or { '' }) {
			if named.len > 9 {
				out << '${rel} names rev ${named}, which is too long to be a rev'
			} else if newer(named, rev) {
				rev = named
			}
		}
	}
	if rev == '' || want_rev.int() > rev.int() {
		rev = want_rev
	}
	if rev != '' {
		out << rev_problems(page, rev)
	}

	// Skill text: Claude Code replaces a dollar sign and a digit in a SKILL.md with a word of the
	// skill's arguments when it loads, so `ret` and such a pair reached the reader as `ret rev`
	// (rev 105). The word ARGUMENTS after a dollar sign is meant and is left alone.
	for rel in skills {
		lines := (os.read_file(os.join_path(root, rel)) or { '' }).split('\n')
		for i, line in lines {
			at := line.index('$') or { continue }
			if line[at..].split('$').any(it.len > 0 && it[0].is_digit()) {
				out << '${rel}:${i + 1} has a $ and a digit, which skill loading replaces with an argument; reword it: ${first_runes(line, 80)}'
			}
		}
	}

	out << long_line_problems(root)
	out << corpus_problems(root)
	return out
}

if os.args.len < 2 || os.args[1] == '' {
	eprintln('check_reference: ${usage}')
	exit(1)
}
root := os.args[1]
want_rev := if os.args.len > 2 { os.args[2] } else { '' }
if !os.is_file(root + '/' + html_rel) {
	exit(0)
}
if want_rev != '' && (want_rev.len > 9 || want_rev.bytes().any(!it.is_digit())) {
	println('- the rev given, "${want_rev}", is not a number of at most nine digits')
	exit(1)
}
mut problems := check(root, want_rev).map('- ' + it)
if node := os.find_abs_path_of_executable('node') {
	// Captured, not written to a temp file: a fixed name in a shared folder follows a link
	// planted there.
	code, said, errors := run(node, ['-e', node_program, root + '/' + js_rel, root + '/' + html_rel])
	if code != 0 {
		problems << '- `node` ended with exit ${code}, so the page and the data file were not checked'
	}
	told := (said + errors).trim_right('\n')
	if told != '' {
		problems << told
	}
}
if problems.len > 0 {
	println(problems.join('\n'))
	exit(1)
}
