#!/usr/bin/env -S v

// check_pr_rev: the rev a PR takes, checked against the branch it goes into. Run by
// .github/workflows/check.yml on every PR; runnable by hand after `git fetch`.
//
// Usage: v hooks/check_pr_rev.vsh <checkout> <base-ref> <PR title>
//
// The page (its `Generated DATE, rev N`) is either at the base's rev, for a PR that changes no
// rule, or one above it. One above needs a title `vreview: rev N - ...`, which becomes the squash
// commit's subject; at the base's rev a title that starts with `vreview: rev` and a digit means
// that another PR took the number first. A PR that changes a SKILL.md and keeps the rev gets a
// notice: not every edit is a rule.
//
// A rev is read as a decimal number, so `rev 08` is rev 8; the title must still spell it as the
// page does. A rev of more than nine digits is refused. Reads committed content only. Exit 0
// when it holds, 1 when not; what does not hold is printed on stdout. A missing or empty
// argument prints the usage on stderr and exits 1.
//
// It is the V form of hooks/check_pr_rev.sh, which it replaced.
import os

const usage = 'usage: check_pr_rev.vsh <checkout> <base-ref> <PR title>'
const page = 'reference/code-review-reference.html'
const title_start = 'vreview: rev '

// fail prints what does not hold on stdout and ends the run with exit 1.
@[noreturn]
fn fail(why string) {
	println('check_pr_rev: ${why}')
	exit(1)
}

// stderr_of reads the stderr of `p` to its end.
fn stderr_of(mut p os.Process) string {
	return p.stderr_slurp()
}

// git runs git in `root` and returns its exit code, its stdout and its stderr, the two read at
// once. It ends the run with exit 1 when git is not on PATH.
fn git(root string, args []string) (int, string, string) {
	exe := os.find_abs_path_of_executable('git') or { fail('git is not on PATH') }
	mut all := ['-C', root]
	all << args
	mut p := os.new_process(exe)
	p.set_args(all)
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

// page_rev returns the first rev the page names at commit `ref`, or '' when the page has none or
// cannot be read there.
fn page_rev(root string, ref string) string {
	_, text, _ := git(root, ['show', '${ref}:${page}'])
	return first_rev(text)
}

// number returns the rev `digits` as a number, or ends the run when it has more than nine
// digits. `whose` names the page for the message.
fn number(digits string, whose string) int {
	if digits.len > 9 {
		fail('the page of ${whose} says rev ${digits}, which is too long to be a rev')
	}
	return digits.int()
}

// names_a_rev reports whether `title` starts with `vreview: rev ` and a digit.
fn names_a_rev(title string) bool {
	return title.starts_with(title_start) && title.len > title_start.len
		&& title[title_start.len].is_digit()
}

// check_rev checks the rev of the commit checked out in `root` against the one at `base_ref`,
// for a PR titled `title`. It returns when the rev holds, after a notice on stdout when a
// SKILL.md changed at the same rev, and ends the run with exit 1 when it does not hold.
fn check_rev(root string, base_ref string, title string) {
	have_text := page_rev(root, 'HEAD')
	main_text := page_rev(root, base_ref)
	if have_text == '' {
		fail('no rev in the page of this PR')
	}
	if main_text == '' {
		fail('no rev in the page of ${base_ref}')
	}
	have := number(have_text, 'this PR')
	main_rev := number(main_text, base_ref)

	if have == main_rev {
		if names_a_rev(title) {
			fail('the title names a rev, but rev ${main_text} is taken: renumber this PR to rev ${main_rev + 1} (page, rule text and title)')
		}
		code, names, errors := git(root, ['diff', '--name-only', '${base_ref}...HEAD', '--',
			'skills/*/SKILL.md'])
		if code != 0 {
			eprint(errors)
			fail('cannot compare with ${base_ref}')
		}
		changed := names.split_into_lines()
		if changed.len > 0 {
			println('::notice::${changed.join(' ')} changed and the page stays at rev ${have_text}. A new or changed rule needs rev ${have + 1}; a wording fix does not.')
		}
	} else if have == main_rev + 1 {
		if !title.starts_with('${title_start}${have_text} - ') {
			fail("the title of this PR must start with '${title_start}${have_text} - '")
		}
	} else {
		fail('the page says rev ${have_text}; main is at rev ${main_text}, so this PR is rev ${main_rev + 1}')
	}
}

if os.args.len < 4 || os.args[1] == '' || os.args[2] == '' || os.args[3] == '' {
	eprintln('check_pr_rev: ${usage}')
	exit(1)
}
check_rev(os.args[1], os.args[2], os.args[3])
