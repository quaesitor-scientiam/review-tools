#!/usr/bin/env -S v

// Cases for hooks/check_claims.vsh, each on a scratch repository: a base commit with one skill,
// the corpus table and the reference page, then a change on top of it, and an outputs folder
// beside the repository. Every case checks the exit code and the whole of stdout; stderr must be
// empty unless the case says otherwise.
//
// Usage: v tests/check_claims/run.vsh      (from anywhere; exits 1 when a case fails)
//
// trace: case 'a_claim_with_its_output': the skill gains "`u32(x) - 1` is 4294967295", the
//   outputs folder holds out.txt with the line "u32(x) - 1 = 4294967295"; the check reads the
//   added line, takes the span `u32(x) - 1` (a call) and the bare number 4294967295, finds both
//   in out.txt, and exits 0 with no output.
// controls: 'a_claim_with_its_output' must pass; 'a_claim_with_no_output' must fail with one
//   line per token. Both run first; if either is wrong no other case means anything.
import os
import time

const limit = 60 * time.second
const repo_root = os.real_path(os.join_path(@DIR, '..', '..')).replace('\\', '/')
const script = repo_root + '/hooks/check_claims.vsh'
const skill = 'skills/a/SKILL.md'
const md = 'reference/code-review-misses.md'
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
	outs  string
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
// stderr. A program still running after `limit` is ended, and its exit code is then -2.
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

fn commit(msg string) {
	g(['add', '-A'])
	g(['-c', 'user.name=c', '-c', 'user.email=c@x', '-c', 'commit.gpgsign=false', 'commit', '-q',
		'-m', msg])
}

// repo makes a fresh repository with a base commit tagged `base`, makes it the current folder,
// and gives it an empty outputs folder beside it, `t.outs`.
fn (mut t T) repo(name string) {
	folder := t.work + '/' + name
	os.mkdir_all(folder) or { panic(err) }
	os.chdir(folder) or { panic(err) }
	g(['init', '-q', '-b', 'main', '.'])
	put(skill, 'a rule\n')
	put(md, '| Class | Angle | What was missed | Detector / check |\n|---|---|---|---|\n')
	put(html, '<p>a page</p>\n')
	commit('base')
	g(['tag', 'base'])
	t.outs = t.work + '/' + name + '_outputs'
	os.mkdir_all(t.outs) or { panic(err) }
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

// expect runs the check on the current folder against `base` and `t.outs`. It must exit 0 and
// print nothing when `lines` is empty, else exit 1 and print exactly `lines`; nothing on stderr.
fn (mut t T) expect(name string, lines []string) {
	o := start(t.check, ['.', 'base', t.outs])
	want := if lines.len == 0 { '' } else { lines.join('\n') + '\n' }
	code := if lines.len == 0 { 0 } else { 1 }
	t.check(name, o.code == code && o.out == want && o.err == '', 'exit ${o.code}, expected ${code}; printed: ${o.out}expected: ${want}on stderr: ${o.err}')
}

// put_lines returns how many lines the file at `path` has.
fn put_lines(path string) int {
	return (os.read_file(path) or { '' }).trim_right('\n').split('\n').len
}

// missing returns the line printed for `token` at `where` with no file of the outputs folder
// holding it.
fn missing(where string, token string) string {
	return '${where}: no file of the outputs folder holds ${token}'
}

// A paragraph of a case that adds many: its text, the line of it, from 0, where its tokens are
// printed, and the tokens.
struct Para {
	text string
	at   int
	want []string
}

// paras adds `ps` to the skill, each after a blank line, and expects each paragraph's tokens at
// its line, in order.
fn (mut t T) paras(name string, ps []Para) {
	mut line := put_lines(skill)
	mut text := ''
	mut want := []string{}
	for p in ps {
		text += '\n' + p.text + '\n'
		first := line + 2
		for w in p.want {
			want << missing('${skill}:${first + p.at}', w)
		}
		line = first + p.text.count('\n')
	}
	add(skill, text)
	t.expect(name, want)
}

// sentences returns the sentences of `text`: each ends at a `.` or a `:` that ends `text` or has
// a space and a capital letter or a backtick after it.
fn sentences(text string) []string {
	mut out := []string{}
	mut from := 0
	for i in 0 .. text.len {
		if text[i] in [`.`, `:`] && (i + 1 == text.len || (i + 2 < text.len && text[i + 1] == ` `
			&& (text[i + 2].is_capital() || text[i + 2] == `\``))) {
			out << text[from..i + 1].trim_space()
			from = i + 1
		}
	}
	if text[from..].trim_space() != '' {
		out << text[from..].trim_space()
	}
	return out
}

// tags_of returns the tags of `text`: `[d`, one or more digits, `]`.
fn tags_of(text string) []string {
	mut out := []string{}
	mut from := 0
	for {
		at := text[from..].index('[d') or { break }
		start := from + at
		mut k := start + 2
		for k < text.len && text[k].is_digit() {
			k++
		}
		if k > start + 2 && k < text.len && text[k] == `]` {
			out << text[start..k + 1]
		}
		from = start + 2
	}
	return out
}

// snake_names returns the words of `text` made of lowercase letters, digits and `_` that hold
// three `_` or more: the names of cases, a name ending in `_` standing for every case it starts.
fn snake_names(text string) []string {
	mut out := []string{}
	mut k := 0
	for k < text.len {
		if !(text[k].is_letter() || text[k].is_digit() || text[k] == `_`) {
			k++
			continue
		}
		start := k
		for k < text.len && ((text[k] >= `a` && text[k] <= `z`) || text[k].is_digit()
			|| text[k] == `_`) {
			k++
		}
		if k == start {
			k++
			continue
		}
		word := text[start..k]
		if word.count('_') >= 3 && (k >= text.len || !text[k].is_letter()) {
			out << word
		}
	}
	return out
}

// header_problems returns what is wrong with the list of what is not counted in `header`, the
// hook's header, as `cases`, the text of this file, gives its cases: a sentence of an item that
// names no case of `cases` and no tag `[dN]`, a tag of the list that marks no case (a `// [dN]`
// comment with a `Para` after it), a tag of a case that no item holds, and a name in the header
// with three `_` or more that is no case. It cannot see whether a case shows what its sentence
// says, a clause after `;` that names nothing, or tags swapped between two sentences.
fn header_problems(header string, cases string) []string {
	mut case_names := []string{}
	mut case_tags := []string{}
	lines := cases.split('\n')
	for i, l in lines {
		for call in ['t.expect(', 't.paras(', 't.check('] {
			if l.trim_space().starts_with(call + "'") {
				case_names << l.all_after(call + "'").all_before("'")
			}
		}
		if l.trim_space().starts_with('// [d') {
			mut k := i + 1
			for k < lines.len && lines[k].trim_space().starts_with('//') {
				k++
			}
			if k < lines.len && lines[k].trim_space().starts_with('Para{') {
				case_tags << l.trim_space().all_after('// ').all_before(']') + ']'
			}
		}
	}
	mut items := []string{}
	mut in_list := false
	for l in header.split('\n') {
		if l.starts_with('// What is not counted') {
			in_list = true
			continue
		}
		if !in_list {
			continue
		}
		if l == '//' {
			break
		}
		if l.starts_with('// - ') || l.starts_with('//   * ') || l.starts_with('// Not outputs:') {
			items << ''
		}
		if items.len > 0 {
			items[items.len - 1] += ' ' + l.trim_left('/ -*')
		}
	}
	if items.len == 0 {
		return ['no item read']
	}
	mut problems := []string{}
	mut list_tags := []string{}
	for item in items {
		for sentence in sentences(item) {
			tags := tags_of(sentence)
			list_tags << tags
			if !sentence.ends_with(':') && tags.len == 0 && !case_names.any(it != ''
				&& sentence.contains(it)) {
				problems << 'names no case: ${sentence}'
			}
		}
	}
	for tag in list_tags {
		if tag !in case_tags {
			problems << '${tag} marks no case'
		}
	}
	for tag in case_tags {
		if tag !in list_tags {
			problems << '${tag} is in no item'
		}
	}
	for name in snake_names(header) {
		if (name.ends_with('_') && !case_names.any(it.starts_with(name)))
			|| (!name.ends_with('_') && name !in case_names) {
			problems << '${name} is no case'
		}
	}
	return problems
}

// A header, the cases it is read with, and the problems header_problems must find.
struct HeaderCase {
	name   string
	header string
	cases  string
	want   []string
}

mut t := T{}
t.work = os.join_path(os.vtmp_dir(), 'check_claims_test_${os.getpid()}').replace('\\', '/')
os.rmdir_all(t.work) or {}
os.mkdir_all(t.work) or { panic(err) }
put(t.work + '/no_config', '')
os.setenv('GIT_CONFIG_GLOBAL', t.work + '/no_config', true)
os.setenv('GIT_CONFIG_SYSTEM', t.work + '/no_config', true)
os.unsetenv('GIT_DIR')
os.unsetenv('GIT_WORK_TREE')
t.check = t.work + '/check_claims.exe'
built := os.exec([@VEXE, '-skip-running', '-o', t.check, script])
if built.exit_code != 0 {
	eprintln('cannot build ${script}: ${built.output}')
	exit(2)
}

println('controls')
t.repo('with_output')
add(skill, 'Missed on: `u32(x) - 1` is 4294967295 there.\n')
put(t.outs + '/out.txt', 'u32(x) - 1 = 4294967295\n')
t.expect('a_claim_with_its_output', [])
t.repo('no_output')
add(skill, 'Missed on: `u32(x) - 1` is 4294967295 there.\n')
put(t.outs + '/out.txt', 'something else\n')
t.expect('a_claim_with_no_output', [missing('${skill}:2', '`u32(x) - 1`'),
	missing('${skill}:2', '4294967295')])
if t.fails > 0 {
	println('a control failed; no other case means anything')
	exit(1)
}

println('which spans are claims')
t.repo('spans')
add(skill, 'calls `f()`, digits `x7`, operators `a && b` and `x >> 31` and `p := q`.\n')
add(skill, 'none: `/adversarial-review`, `--fix`, `a[..n]`, `x.y`, `-native`, `a-b`, `go to work`, `&& x`, `x &&`, `a <=>= b`.\n')
t.expect('a_digit_a_call_or_an_operator_between_spaces', [
	missing('${skill}:2', '`f()`'),
	missing('${skill}:2', '`x7`'),
	missing('${skill}:2', '`a && b`'),
	missing('${skill}:2', '`x >> 31`'),
	missing('${skill}:2', '`p := q`'),
])
t.repo('odd_ticks')
add(skill, 'a `f(1)` and an open ` tick with 123\n')
t.expect('an_unmatched_backtick_opens_no_span', [missing('${skill}:2', '`f(1)`'),
	missing('${skill}:2', '123')])

println('which bare numbers are claims')
t.repo('numbers')
add(skill, 'values 128 and 4_294_967_295, small 12, rev 161, on 2026-12-06, word abc123, v1.234.\n')
t.expect('three_digits_or_more_not_a_rev_a_date_or_part_of_a_word', [
	missing('${skill}:2', '128'),
	missing('${skill}:2', '4_294_967_295'),
])
t.repo('date_like')
add(skill, 'not dates: 2023+12-06 2024-x2-06 2025-1x-06 2026-12+06 2027-12-x6 2028-12-0x 2029-12-0 12345-12-06\n')
t.expect('only_a_whole_year_month_day_is_a_date', ['2023', '2024', '2025', '2026', '2027', '2028',
	'2029', '12345'].map(missing('${skill}:2', it)))
t.repo('number_edges')
add(skill, 'not 789_ end, 5000ms no, 100.5 no; counted: prev 161, ends at 300.\n')
add(skill, '\nrev 163 alone\n')
t.expect('underscores_letters_dots_and_the_word_rev', [missing('${skill}:2', '161'),
	missing('${skill}:2', '300')])
t.repo('number_before_a_full_stop')
add(skill, 'it took 250. Then 1.5 and 7.25 more.\n')
t.expect('a_number_that_ends_a_sentence_is_counted', [missing('${skill}:2', '250')])
t.repo('number_at_the_end')
add(skill, 'a number ends this line 456_\n')
t.expect('an_underscore_that_ends_the_line', [])
// CONTRIBUTING.md names these spellings outside a span as not seen, or seen in parts.
t.repo('number_spellings')
add(skill, 'hex 0x1234_5678 and 0xab123cd, exponent 2e100, grouped 4,294,967,295\n')
t.expect('hex_and_exponent_are_not_seen_and_a_grouped_number_is_seen_by_group', [
	missing('${skill}:2', '294'),
	missing('${skill}:2', '967'),
	missing('${skill}:2', '295'),
])
// A token is matched as text, so a number passes inside a longer one (CONTRIBUTING.md).
t.repo('number_inside_a_longer_one')
add(skill, 'it gave 256\n')
put(t.outs + '/out.txt', 'total 1256\n')
t.expect('a_number_inside_a_longer_one_passes', [])
put(t.outs + '/out.txt', 'total 999\n')
t.expect('a_number_held_nowhere_is_counted', [missing('${skill}:2', '256')])
t.repo('number_in_context')
put(skill, 'a rule\nsee 777 and `f(x +\n')
commit('context')
g(['tag', '-f', 'base'])
add(skill, '2)` holds\n')
t.expect('a_number_of_a_line_before_is_not_this_line_s', [missing('${skill}:3', '`f(x + 2)`')])
t.repo('number_in_span')
add(skill, 'the span `x + 300` holds a number.\n')
t.expect('a_number_inside_a_span_is_part_of_the_span', [missing('${skill}:2', '`x + 300`')])

println('a line in its block')
t.repo('across_lines')
put(skill, 'a rule (rev\n  see `f(x +\n\nan open ` tick\n- item one\n')
commit('block')
g(['tag', '-f', 'base'])
put(skill, 'a rule (rev\n  161) holds\n  see `f(x +\n  1)` gave 1000\n\nan open ` tick\n- item one\n  `g(2)` 500\n')
t.expect('a_span_and_a_rev_across_a_line_break_and_blocks_that_stop_them', [
	missing('${skill}:4', '`f(x + 1)`'),
	missing('${skill}:4', '1000'),
	missing('${skill}:8', '`g(2)`'),
	missing('${skill}:8', '500'),
])
// Each block below opens a span with `f(` and the added line closes one with `1)`: across a
// block's start the two make no span, and only the added line's number counts.
for name, start in {
	'blank_line': '\n'
	'fence':      '```\n'
	'heading':    '# A heading\n'
	'star_item':  '* an item\n'
	'plus_item':  '+ an item\n'
	'numbered':   '1. an item\n'
	'paren_item': '1) an item\n'
} {
	t.repo('stop_${name}')
	put(skill, 'a rule\nopen `f(\n' + start)
	commit('open')
	g(['tag', '-f', 'base'])
	add(skill, '1)` 555\n')
	n := put_lines(skill)
	t.expect('a_block_starts_at_a_${name}', [missing('${skill}:${n}', '555')])
}
// A line that starts with `. ` is no numbered item, so the span runs across it.
t.repo('no_stop_dot')
put(skill, 'a rule\nopen `f(\n. x\n')
commit('open')
g(['tag', '-f', 'base'])
add(skill, '1)` 555\n')
t.expect('a_line_starting_with_a_dot_is_no_item', [
	missing('${skill}:4', '`f( . x 1)`'),
	missing('${skill}:4', '555'),
])
// The three backticks of a fence before the block would pair with the added line's.
t.repo('fence_ticks')
put(skill, 'a rule\n```\n')
commit('fence')
g(['tag', '-f', 'base'])
add(skill, 'x `f(1)` 555\n')
t.expect('the_ticks_of_a_fence_are_not_in_the_block', [
	missing('${skill}:3', '`f(1)`'),
	missing('${skill}:3', '555'),
])
// As in CommonMark, a numbered item other than 1 does not end a paragraph: a wrapped `12. x` or
// `161) holds` stays in it. In a block that began with a numbered item, any number starts one.
t.repo('no_stop_number')
put(skill, 'a rule\nopen `f(\n12. an item\n')
commit('open')
g(['tag', '-f', 'base'])
add(skill, '1)` 555\n')
t.expect('a_numbered_line_other_than_1_ends_no_paragraph', [
	missing('${skill}:4', '`f( 12. an item 1)`'),
	missing('${skill}:4', '555'),
])
t.repo('stop_in_a_list')
put(skill, '3. an item `f(\n')
commit('list')
g(['tag', '-f', 'base'])
add(skill, '4. next `g(2)` 555\n')
t.expect('in_a_numbered_list_the_next_number_starts_an_item', [
	missing('${skill}:2', '`g(2)`'),
	missing('${skill}:2', '555'),
])
// A block has no limit of lines: a span runs across all of them.
t.repo('long_block')
put(skill, 'a rule `f(\n' + 'x\n'.repeat(40))
commit('long block')
g(['tag', '-f', 'base'])
add(skill, '1)` 555\n')
t.expect('a_span_runs_across_any_number_of_lines_of_its_block', [
	missing('${skill}:42', '`f( ' + 'x '.repeat(40) + '1)`'),
	missing('${skill}:42', '555'),
])
// A span closed above the added line does not pair its closing backtick with the added line's.
t.repo('window_inside_a_span')
put(skill, '- an item\n' + 'x\n'.repeat(2) + 'open `span\nclose` here\n' + 'x\n'.repeat(39))
commit('long item')
g(['tag', '-f', 'base'])
add(skill, 'the value `x + 1` holds\n')
t.expect('a_window_that_starts_inside_a_span', [missing('${skill}:45', '`x + 1`')])
// A span that the added line opens and an unchanged line below closes counts at the added line.
t.repo('span_closed_below')
put(skill, 'a rule\nthat 1)` holds\n')
commit('below')
g(['tag', '-f', 'base'])
put(skill, 'a rule `f(x +\nthat 1)` holds\n')
t.expect('a_span_closed_on_an_unchanged_line_below_counts', [missing('${skill}:1', '`f(x + that 1)`')])
// A span of two backticks closes only at the next run of two, and may hold one backtick.
t.repo('double_ticks')
add(skill, 'a ``f(`1`)`` and `` g(2) `` hold\n')
t.expect('a_span_of_two_backticks', [missing('${skill}:2', '`f(`1`)`'), missing('${skill}:2',
	'`g(2)`')])
// Not modelled: indented code is read as text, like a paragraph. An HTML block holds no span, and
// its numbers count.
t.repo('indented_and_html')
add(skill, '\n    indented `f(1)` 701\n\n<div>`g(2)` 702</div>\n')
t.expect('indented_code_is_read_as_text_and_an_html_block_holds_no_span', [
	missing('${skill}:3', '`f(1)`'),
	missing('${skill}:3', '701'),
	missing('${skill}:5', '702'),
])
// An HTML block of types 1 to 6 ends a paragraph, one of type 7 does not; types 1 to 5 end at the
// line that holds their end, the others at a blank line.
t.repo('html_blocks')
add(skill, '\npara `f(\n<base>..HEAD `x` 703\n\npara `h(\n<span>\nq 4)` z\n\n<!-- c -->\n`k(5)` and\n<pre>\n`m(6)`\n</pre> `n(7)`\nafter `p(8)`\n')
t.expect('html_blocks_of_each_kind', [
	missing('${skill}:4', '703'),
	missing('${skill}:8', '`h( <span> q 4)`'),
	missing('${skill}:11', '`k(5)`'),
	missing('${skill}:15', '`p(8)`'),
])
t.repo('blank_added')
add(skill, '\n')
t.expect('an_added_blank_line', [])
t.repo('table_rows')
put(md, '| a | A | `x(1 | b |\n')
commit('row')
g(['tag', '-f', 'base'])
add(md, '| c | A | 2)` 600 | d |\n')
t.expect('a_table_row_takes_no_context', [missing('${md}:2', '600')])
t.repo('two_hunks')
put(skill, 'a rule `f(3)` 333\nb\nc\nd\ne\n')
commit('hunks')
g(['tag', '-f', 'base'])
put(skill, 'a rule\nb\nc\nd\ne\nmoved `f(3)` 333\n')
t.expect('a_token_removed_in_one_hunk_counts_where_another_adds_it', [
	missing('${skill}:6', '`f(3)`'),
	missing('${skill}:6', '333'),
])
t.repo('edited_page_line')
put(html, "'<strong>old</strong> <code>f(1)</code> gave 100',\n")
commit('page')
g(['tag', '-f', 'base'])
put(html, "'<strong>old</strong> <code>f(1)</code> gave 100, and <code>f(2)</code> 200',\n")
t.expect('an_edited_line_counts_only_the_tokens_it_gained', [
	missing('${html}:1', '`f(2)`'),
	missing('${html}:1', '200'),
])

println('which files and lines')
t.repo('files')
for path in ['skills/adversarial-review/SKILL.md', 'skills/a/deep/SKILL.md', 'docs/notes.md',
	'skills/b/SKILL.md', 'reference/code-review-misses-data.js', 'skills/a/notes.md',
	'skills/.hidden/SKILL.md', 'skills/d/SKILL.md/x.md'] {
	put(path, 'x\n')
}
commit('more files')
g(['tag', '-f', 'base'])
add(md, '| c | A | `i8(3) + -128` is i8 | none |\n')
add(html, '<li><code>x &lt;&lt; 2</code> gives 512 <span data-x="999"></span></li>\n')
add('skills/adversarial-review/SKILL.md', 'process `f(1)` 777\n')
add('skills/a/deep/SKILL.md', 'deep `g(2)` 888\n')
add('docs/notes.md', 'notes `h(3)` 999\n')
add('reference/code-review-misses-data.js', '"<td>`j(5)` 555</td>",\n')
add('skills/b/SKILL.md', 'another skill `k(4)`\n')
add('skills/a/notes.md', 'notes `n(7)` 701\n')
add('skills/.hidden/SKILL.md', 'hidden `n(8)` 801\n')
add('skills/d/SKILL.md/x.md', 'below `n(9)` 901\n')
put('skills/c/SKILL.md', 'untracked `m(6)` 666\n')
t.expect('the_skills_the_table_and_the_page_with_code_spans_decoded', [
	missing('${md}:3', '`i8(3) + -128`'),
	missing('${html}:2', '`x << 2`'),
	missing('${html}:2', '512'),
	missing('skills/b/SKILL.md:2', '`k(4)`'),
])
t.repo('committed')
add(skill, 'one `f(1)`\n')
commit('one')
add(skill, 'two `f(2)`\n')
t.expect('committed_and_uncommitted_lines_since_base', [
	missing('${skill}:2', '`f(1)`'),
	missing('${skill}:3', '`f(2)`'),
])
t.repo('old_lines')
put(skill, 'old `f(9)` 999\n')
commit('old')
g(['tag', '-f', 'base'])
put(skill, 'new line\nold `f(9)` 999\n')
t.expect('a_line_already_on_base_is_not_counted', [])
put(skill, 'old `f(8)` 999\n')
t.expect('an_edited_line_counts_what_it_gained', [missing('${skill}:1', '`f(8)`')])

println('the outputs folder')
t.repo('claims_md')
add(skill, 'a `f(1)` claim\n')
put(t.outs + '/claims.md', '| `f(1)` | out.txt |\n')
put(t.outs + '/not_claims.txt', '')
t.expect('the_claims_table_is_no_output', [missing('${skill}:2', '`f(1)`')])
put(t.outs + '/sub/out.txt', 'f(1)\n')
t.expect('a_file_in_a_folder_below_is_no_output', [missing('${skill}:2', '`f(1)`')])
put(t.outs + '/probe.v', 'fn main() { println(f(1)) }\n')
t.expect('any_other_file_is_an_output', [])
t.repo('allowed')
add(skill, 'gate `\$if linux && amd64` and 2048\n')
put(t.outs + '/not_claims.txt', '\$if linux && amd64\ta gate name, not a value\n\n2048\ta page size named for scale\n')
t.expect('allowed_tokens', [])
put(t.outs + '/not_claims.txt', '\$if linux && amd64\n2048\t \n')
o := start(t.check, ['.', 'base', t.outs])
t.check('an_allowed_token_with_no_reason_is_refused', o.code == 1
	&& o.out == 'not_claims.txt:1 gives no reason after a tab\nnot_claims.txt:2 gives no reason after a tab\n'
	&& o.err == '', 'exit ${o.code}; printed: ${o.out}; on stderr: ${o.err}')

println('entities, ids and hashes')
// The page is decoded as encoding.html decodes it: named and numeric references, in a span and
// outside one, so `&#8594;` and `&#125;` are no numbers.
t.repo('page_entities')
add(html, '<li><code>x &le; 1 &amp;&amp; y</code> <code>&#123; f(2) &#125;</code> &#8594; &#125; then 300</li>\n')
t.expect('page_named_and_numeric_entities', [
	missing('${html}:2', '`x ≤ 1 && y`'),
	missing('${html}:2', '`{ f(2) }`'),
	missing('${html}:2', '300'),
])
// A rev, a list of revs, a PR or issue number and a comment id are no claims; 555 is one.
t.repo('ids')
add(skill, 'Rev 146 and revs 110, 111 and rev 113 to 119, PR 33236, #28164, vlang/v#31407, issuecomment-4814790748, comment 4814790748, RFC 9114, pull/1234, but 555\n')
t.expect('revs_prs_and_ids_are_no_claims', [missing('${skill}:2', '555')])
// After a `-` only a lowercase letter makes an id, and after a `/` only a GitHub path word: the
// rest are values, and a number at the very start reads no character before its `-`.
t.repo('values_after_a_letter')
add(skill, 'P-256, SHA-384, range/101, HEAD/204, bytes/292, round-135, issues/77777\n\n-500 at the start\n')
t.expect('a_value_after_an_uppercase_letter_or_a_slash_counts', [
	missing('${skill}:2', '256'),
	missing('${skill}:2', '384'),
	missing('${skill}:2', '101'),
	missing('${skill}:2', '204'),
	missing('${skill}:2', '292'),
	missing('${skill}:4', '500'),
])
// A span that reads as a commit hash is no claim; the other spans with a digit are.
t.repo('hashes')
add(skill, 'commit `ebdee3a7de` and `704ce5b0`, not `abc1234_x`, value `f(1)`\n')
t.expect('a_commit_hash_span_is_no_claim', [missing('${skill}:2', '`abc1234_x`'),
	missing('${skill}:2', '`f(1)`')])
// A hash has 7 to 40 characters, a to f and digits, a letter among them.
h40 := 'a'.repeat(39) + '1'
h41 := 'a'.repeat(40) + '1'
t.repo('hash_bounds')
add(skill, '`a00000f` `abcde1` `${h40}` `${h41}` `abcdeg1` `4294967`\n')
t.expect('a_hash_has_7_to_40_hex_digits_and_a_letter', [
	missing('${skill}:2', '`abcde1`'),
	missing('${skill}:2', '`${h41}`'),
	missing('${skill}:2', '`abcdeg1`'),
	missing('${skill}:2', '`4294967`'),
])
// The page: a span the allow file names leaves no number behind; references are decoded outside
// the spans too; two numbers of one line come out in their order, in the page and in the table.
t.repo('page_more')
add(html, '<p><code>f(300)</code> &#49;&#50;&#51; then 400 and 500</p>\n')
add(md, '| c | A | 600 and 700 | d |\n')
put(t.outs + '/not_claims.txt', 'f(300)\tnamed for the test\n')
t.expect('a_page_line_and_a_table_row_with_several_tokens', [
	missing('${md}:3', '600'),
	missing('${md}:3', '700'),
	missing('${html}:2', '123'),
	missing('${html}:2', '400'),
	missing('${html}:2', '500'),
])
// An edit of two lines: each removed line is matched with its own number.
t.repo('edited_two_lines')
put(skill, 'a rule\nfoo `f(1)`\nbar 555\n')
commit('two')
g(['tag', '-f', 'base'])
put(skill, 'a rule\nfoo `f(1)` z\nbar 555 z\n')
t.expect('an_edit_of_two_lines_counts_neither_old_token', [])

println('spans as CommonMark pairs them')
// The table's rows pair backtick runs as a skill's lines do.
t.repo('table_runs')
add(md, '| c | A | `` x`1 `` and `g(2)` then `x.y` and 444 | d |\n')
t.expect('a_table_row_pairs_runs_of_the_same_length', [
	missing('${md}:3', '`x`1`'),
	missing('${md}:3', '`g(2)`'),
	missing('${md}:3', '444'),
])
// A run of one closes at the next run of one, past a run of two; a run of two with no other run
// of two is text, and so is the single backtick after it.
t.repo('runs')
add(skill, 'x `a``1` y ``f(2)` z\n')
t.expect('a_run_closes_only_at_a_run_of_its_length', [missing('${skill}:2', '`a``1`')])
// One space is stripped only when the span has one at both ends.
t.repo('one_sided_space')
add(skill, 'a ` f(1)` and `g(2) ` b\n')
t.expect('a_space_at_one_end_stays', [missing('${skill}:2', '` f(1)`'), missing('${skill}:2',
	'`g(2) `')])
t.repo('two_lines')
add(skill, 'one `f(1\n2)` two\n')
t.expect('a_claim_on_two_added_lines_counts_at_the_last', [missing('${skill}:3', '`f(1 2)`')])
// A span whose two added lines are in two hunks is printed once, at the last.
t.repo('two_hunks_one_span')
put(skill, 'a rule\nopen\nmid\nclose\n')
commit('lines')
g(['tag', '-f', 'base'])
put(skill, 'a rule\nopen `f(1\nmid\nq 2)` close\n')
t.expect('a_span_across_two_hunks_counts_once', [missing('${skill}:4', '`f(1 mid q 2)`')])
t.repo('number_first')
add(skill, '\n300 starts a line\n')
t.expect('a_number_that_starts_a_block', [missing('${skill}:3', '300')])
// In a numbered item a wrapped line without a number stays in the item.
t.repo('wrapped_item')
add(skill, '\n1. item `f(1\n   wrapped 2)` 555\n')
t.expect('a_wrapped_line_of_a_numbered_item_stays_in_it', [
	missing('${skill}:4', '`f(1 wrapped 2)`'),
	missing('${skill}:4', '555'),
])
t.repo('crlf')
put(skill, 'a rule\r\n')
commit('crlf')
g(['tag', '-f', 'base'])
add(skill, 'x `f(1\r\n2)` 555\r\n')
t.expect('lines_that_end_in_cr_lf', [missing('${skill}:3', '`f(1 2)`'), missing('${skill}:3',
	'555')])

println('what CommonMark reads otherwise (named in the header)')
t.repo('fenced')
add(skill, '\n```\nx 1000\n```\n')
t.expect('the_content_of_a_fence_is_read_as_text', [missing('${skill}:4', '1000')])
// `#` with no space after it starts no heading, so the span runs on; a heading is one line.
t.repo('hash_no_space')
put(skill, 'a rule\nopen `f(\n#27413) wrapped\n')
commit('open')
g(['tag', '-f', 'base'])
add(skill, 'x)` 555\n')
t.expect('a_hash_with_no_space_after_it_starts_no_heading', [
	missing('${skill}:4', '`f( #27413) wrapped x)`'),
	missing('${skill}:4', '555'),
])
t.repo('heading')
add(skill, '\n# Heading `f(\n1)` 555\n\n####### seven `g(\n2)`\n')
t.expect('a_heading_is_one_line', [missing('${skill}:4', '555'), missing('${skill}:7',
	'`g( 2)`')])
// A `>` line ends a paragraph; the lines of a quote, and a lazy line after them, are one block.
t.repo('quote')
add(skill, '\npara `open\n> quote g(9)` x\n\n> a `f(1\n> 2)` b\n>\n> c `h(3\nlazy 4)`\n')
t.expect('a_quote_ends_a_paragraph_and_its_lines_are_one_block', [
	missing('${skill}:7', '`f(1 2)`'),
	missing('${skill}:10', '`h(3 lazy 4)`'),
])
// Spaces at the end of a line stay in the span, and the line break reads as one more.
t.repo('trailing_spaces')
add(skill, '`f(1   \n   B2)`\n')
t.expect('spaces_at_the_end_of_a_line_stay_in_a_span', [missing('${skill}:3', '`f(1    B2)`')])
// Raw HTML and an autolink that start before a backtick take it, as in CommonMark.
t.repo('raw_html')
add(skill, '<a href="`">`h(7)`\n\nsee <https://x.y/`p> and `f(3)`\n\nc <!-- ` --> `f(4)` <b>`f(5)`</b>\n')
t.expect('raw_html_and_an_autolink_take_a_backtick', [
	missing('${skill}:2', '`h(7)`'),
	missing('${skill}:4', '`f(3)`'),
	missing('${skill}:6', '`f(4)`'),
	missing('${skill}:6', '`f(5)`'),
])
// The page reads a <code> tag with attributes as a span too.
t.repo('code_attributes')
add(html, '<p><code style="font-size:11px">f(3) + 4</code> 777 <codex>f(8)</codex></p>\n')
t.expect('a_code_tag_with_attributes_is_a_span', [missing('${html}:2', '`f(3) + 4`'),
	missing('${html}:2', '777')])
t.repo('indented_number')
put(skill, '1. item `f(\n   161) wrapped\n')
commit('item')
g(['tag', '-f', 'base'])
add(skill, '   x)` 555\n')
t.expect('in_a_numbered_item_any_numbered_line_starts_a_block', [missing('${skill}:3', '555')])
// A table in a skill is read row by row and cell by cell: `\|` is a `|` in a span, and a span
// does not cross a cell. Without its delimiter row the lines are a paragraph.
t.repo('skill_table')
add(skill, '\n| a | `f(1) \\| g(2)` |\n|---|---|\n| b | `h(3 |\n| c | 4)` 555 |\n\n| d | `k(5 |\n| e | 6)` |\n')
t.expect('a_table_in_a_skill_is_read_by_cells', [
	missing('${skill}:3', '`f(1) | g(2)`'),
	missing('${skill}:6', '555'),
	missing('${skill}:9', '`k(5 | | e | 6)`'),
])
// The table decodes no character reference; GitHub shows 456 here.
t.repo('corpus_entity')
add(md, '| c | A | x &#52;&#53;&#54; |\n')
t.expect('a_corpus_entity_is_not_decoded', [])
// The corpus table reads its cells the same way.
t.repo('table_cells')
add(md, '| c | A | `x = x \\|\\| y` and 300 | `g(1 | 2)` | `h(3)` |\n')
put(t.outs + '/out.txt', 'x = x || y\n300\n')
t.expect('a_corpus_row_is_read_by_cells', [missing('${md}:3', '`h(3)`')])
// A backslash escapes the backtick after it, and an escaped backslash escapes nothing.
t.repo('backslash')
add(skill, 'a \\`f(1)` b\n\nc \\\\`f(2)` d\n')
t.expect('a_backslash_escapes_a_backtick', [missing('${skill}:4', '`f(2)`')])
t.repo('lazy')
put(skill, '- item `f(\n')
commit('item')
g(['tag', '-f', 'base'])
add(skill, 'lazy 1)` 555\n')
t.expect('a_lazy_continuation_stays_in_its_item', [
	missing('${skill}:2', '`f( lazy 1)`'),
	missing('${skill}:2', '555'),
])

println('raw HTML and autolinks, one paragraph per guard')
// Each paragraph holds a construct with a backtick in it, then `f(N)`: raw HTML that CommonMark
// reads takes the backtick and leaves `f(N)` a span; anything else lets the backtick open a span
// that ends at the first backtick of `f(N)`. A paragraph that ends in a cut construct must not
// stop the check.
long_scheme := 'a'.repeat(33)
long_label := 'c'.repeat(64)
t.repo('raw_html_edges')
t.paras('raw_html_as_commonmark_reads_it', [
	Para{'x <!--> `9 --> `f(1)`', 0, ['`9 --> `']},
	Para{'x <!---> `8 --> `f(2)`', 0, ['`8 --> `']},
	Para{'x <? `7 ?> `f(3)`', 0, ['`f(3)`']},
	Para{'x <![CDATA[ `6 ]]> `f(4)`', 0, ['`f(4)`']},
	Para{'x <!DOC `5> `f(5)`', 0, ['`f(5)`']},
	Para{"x <a b='>`4'> `f(6)`", 0, ['`f(6)`']},
	Para{'x <!', 0, []},
	Para{'x <ab `3 x> `f(7)`', 0, ['`3 x> `']},
	Para{'x <!1 `2> `f(8)`', 0, ['`2> `']},
	Para{'x <', 0, []},
	Para{'x </', 0, []},
	Para{"x <1 a='`3'> `f(9)`", 0, ["`3'> `"]},
	Para{'x <abc', 0, []},
	Para{'x </a', 0, []},
	Para{'x <a ', 0, []},
	Para{'x <a /', 0, []},
	Para{'x <a `>9 `f(4)`', 0, ['`>9 `']},
	Para{'x <a /`7 `f(5)`', 0, ['`7 `']},
	Para{'x <a b="x"c="`1"> `f(6)`', 0, ['`1"> `']},
	Para{'x <a bc', 0, []},
	Para{"x <a _x='`3'> `f(7)`", 0, ['`f(7)`']},
	Para{"x <a 9='`3'> `f(8)`", 0, ["`3'> `"]},
	Para{'x <a b ', 0, []},
	Para{"x <a b c='`2'> `f(9)`", 0, ['`f(9)`']},
	Para{'x <a b= ', 0, []},
	Para{'x <a b=', 0, []},
	Para{"x <a b=c d='`5'> `f(1)`", 0, ['`f(1)`']},
	Para{'x <a b=c`2 >`f(5)`', 0, ['`2 >`']},
	Para{'x <a b=c', 0, []},
	Para{'x <http', 0, []},
	Para{'x <${long_scheme}:`5> `f(1)`', 0, ['`5> `']},
	Para{'x <1a:`5> `f(2)`', 0, ['`5> `']},
	Para{'x <a1:`5> `f(3)`', 0, ['`f(3)`']},
	Para{'x <a+b:`5> `f(4)`', 0, ['`f(4)`']},
	Para{'x <a_b:`5> `f(5)`', 0, ['`5> `']},
	Para{'x <http://a `5> `f(6)`', 0, ['`5> `']},
	Para{'x <http://a<`5> `f(7)`', 0, ['`5> `']},
	Para{'x <x"`1@c.d> `f(8)`', 0, ['`1@c.d> `']},
	Para{'x <xy`1@c.d> `f(1)`', 0, ['`f(1)`']},
	Para{'x <1`1@c.d> `f(2)`', 0, ['`f(2)`']},
	Para{'x <x`1@-c> `f(3)`', 0, ['`1@-c> `']},
	Para{'x <x`1@c-> `f(4)`', 0, ['`1@c-> `']},
	Para{'x <x`1@c..d> `f(5)`', 0, ['`1@c..d> `']},
	Para{'x <x`1@${long_label}> `f(6)`', 0, ['`1@${long_label}> `']},
	Para{'x <x`1@c_d> `f(7)`', 0, ['`1@c_d> `']},
	Para{'x <x`1@cd> `f(8)`', 0, ['`f(8)`']},
	Para{'x <x`1@c1> `f(9)`', 0, ['`f(9)`']},
	Para{'x <x`1@c-d> `f(1)`', 0, ['`f(1)`']},
	Para{"x <h1 x='`5'> `f(1)`", 0, ['`f(1)`']},
	Para{"x <my-tag x='`5'> `f(2)`", 0, ['`f(2)`']},
	Para{'x <a b=\' c="`2"> `f(3)`', 0, ['`2"> `']},
])

println('blocks, one paragraph per guard')
t.repo('block_edges')
t.paras('blocks_as_commonmark_and_gfm_read_them', [
	// A list numbered 0 is a numbered item too.
	Para{'0. a `f(\n2. b 1)` 555', 1, ['555']},
	// A number of ten digits starts no item, and any spelling of 1 does.
	Para{'para `f(\n0000000001. x 1)` 555', 1, ['`f( 0000000001. x 1)`', '555']},
	Para{'para `f(\n01. x 1)` 555', 1, ['555']},
	Para{'Xdiv `f(1)`', 0, ['`f(1)`']},
	Para{'<script>\n`f(2)`\n</script>', 0, []},
	Para{'<pre\n</pre>', 0, []},
	Para{'<prefix `f(3)`', 0, ['`f(3)`']},
	Para{'para `f(\n<!-- x -->\n1)`', 0, []},
	Para{'para `g(\n<? x ?>\n2)`', 0, []},
	Para{'para `h(\n<![CDATA[ x ]]>\n3)`', 0, []},
	Para{'<!', 0, []},
	Para{'para `k(\n<!1 x>\n4)`', 2, ['`k( <!1 x> 4)`']},
	Para{'</', 0, []},
	Para{'<div', 0, []},
	Para{'<div=x `f(5)`', 0, ['`f(5)`']},
	Para{'<hr/> `f(6)`', 0, []},
	Para{'<pre/>\n`f(7)`', 1, []},
	Para{'<script/>\n`f(7)`', 1, []},
	Para{'<style/>\n`f(7)`', 1, []},
	Para{'<textarea/>\n`f(7)`', 1, []},
	Para{'<abc `f(8)`', 0, ['`f(8)`']},
	Para{'<b>`f(9)`', 0, ['`f(9)`']},
	Para{'> # Title `f(\n> 1)` z', 0, []},
	Para{'<!--\n\n`f(9)`\n-->', 0, []},
	Para{'<div>301 401</div>', 0, ['301', '401']},
	Para{'> | `f(1 |\n|---|\n2)` |', 2, ['`f(1 | |---| 2)`']},
	Para{'| a | b |\n|---|---|\n```\n| `f(3 |\n| 4)` |\n```', 4, ['`f(3 | | 4)`']},
	Para{'| a | b |\n|---|---|\n- `f(1 |\n  2)`', 3, ['`f(1 | 2)`']},
	Para{'> a `f(\n>\n> 1)`', 0, []},
	Para{'a~-321', 0, ['321']},
	Para{'para `f(\n#\n1)`', 0, []},
	Para{'h1 | h2\n--- | ---\n`f(1)` | 444', 2, ['`f(1)`', '444']},
	Para{'| a |\n| - |\n| `f(2 |\n| 3)` |', 0, []},
	Para{'| a |\n| : |\n| `f(4 |\n| 5)` |', 3, ['`f(4 | | 5)`']},
	Para{'a\n|---|\n`f(6)` 555', 2, ['`f(6)`', '555']},
	Para{'| a | b |\n|---|\n`f(7 | 8)`', 2, ['`f(7 | 8)`']},
	Para{'a `f(\n---\n1)`', 0, []},
	Para{'a `f(\n===\n1)`', 0, []},
	Para{'a `f(\n***\n1)`', 0, []},
	Para{'***\na `f(\n1)`', 2, ['`f( 1)`']},
	Para{'x\n<b>\n|---|\ny `f(1 | 2)`', 0, []},
	Para{'a | b\n- | -\n`f(1 | 2)`', 2, ['`f(1 | 2)`']},
	Para{'x `f(\na)` 555\n--', 1, ['`f( a)`', '555']},
	Para{'a `f(\n**\n1)`', 2, ['`f( ** 1)`']},
	Para{'a `f(\n+++\n1)`', 2, ['`f( +++ 1)`']},
	Para{'a `f(\n--\n1)`', 0, []},
	Para{'> a `f(\n==\n1)`', 2, ['`f( == 1)`']},
	Para{'para `f(\n<script>\n1)`\n</script>', 0, []},
	Para{'# a | b\n--|--\n`f(1 | 2)`', 2, ['`f(1 | 2)`']},
])
// The corpus and the page: cells in their order, a line that is no row, a page line that starts
// with `|`, a span with no claim, and a `<code` cut at the end of a line.
t.repo('row_and_page_edges')
add(md, '| c | 600 | 700 |\nx `a | b(1)`\n')
add(html, '|<code>f(2)</code> 300\n<code>abc</code> y <code\n')
t.expect('cells_lines_and_tags_at_their_edges', [
	missing('${md}:3', '600'),
	missing('${md}:3', '700'),
	missing('${md}:4', '`a | b(1)`'),
	missing('${html}:2', '`f(2)`'),
	missing('${html}:2', '300'),
])
// A skill whose last line holds a `|` and no line break.
t.repo('no_last_line_break')
put(skill, 'a rule\nx | y')
t.expect('a_last_line_with_a_bar_and_no_line_break', [])
// Shapes the hook reads otherwise than GitHub, each named in the header with its tag: the hook's
// output is pinned here, and GitHub's reading is in the comment.
t.repo('named_differences')
t.paras('named_differences_from_github', [
	// [d1] GitHub: no fence, as its info string holds a backtick; a span `y ` and 555.
	Para{'para\n```x`y\n`f(1)` 555', 2, ['`f(1)`', '555']},
	// [d2] GitHub: a fence, with no span.
	Para{'~~~\n`f(1)` 555\n~~~', 1, ['`f(1)`', '555']},
	// [d3] GitHub: the fence of four backticks holds the line of three, and no span.
	Para{'````\n```\n`g(2)` 666\n````', 2, ['`g(2)`', '666']},
	// [d4] GitHub: an HTML block in the quote, with no span; one after the quote ends it.
	Para{'> <div>\n> `f(1)` 555', 1, ['`f(1)`', '555']},
	Para{'> a `f(\n<div>\n1)`', 2, ['`f( <div> 1)`']},
	// [d5] GitHub: a table in the quote, with `a|b(1)` in its cell.
	Para{'> | a |\n> |---|\n> | `a\\|b(1)` |', 2, ['`a\\|b(1)`']},
	// [d6] GitHub: a heading in the quote, and no span.
	Para{'> a `x\n> =\n> y(1)` b', 2, ['`x = y(1)`']},
	// [d7] GitHub: drops a cell past the header's count.
	Para{'| a |\n|---|\n| b | `f(1)` 555 |', 2, ['`f(1)`', '555']},
	// [d8] GitHub: `f(1)` is a span after a link reference definition whose title holds a backtick.
	Para{'[r]: /u "t`x"\nsee `f(1)` 555', 1, ['555']},
	Para{'[r]: /u\n   "t`x"\nsee `f(1)` 555', 2, ['555']},
	// [d9] GitHub: a backtick in a link's destination, title or label opens no span.
	Para{'[a](/x`y) `f(1)` 555', 0, ['555']},
	Para{'[a](/u "t`x") `f(1)` 555', 0, ['555']},
	Para{'[a][b`c] `f(1)` 555\n\n[b`c]: /u', 0, ['555']},
	// [d10] GitHub: shows 456.
	Para{'value &#52;&#53;&#54; and `f(1)`', 0, ['`f(1)`']},
	// [d11] GitHub: a line indented 4 columns or by a tab continues the paragraph or item.
	Para{'para `f(\n    # x 1)` 555', 1, ['555']},
	Para{'para `f(\n    - x 1)` 555', 1, ['555']},
	Para{'para `f(\n    ```\n1)` 555', 2, ['555']},
	Para{'para `f(\n\t# x 1)` 555', 1, ['555']},
	Para{'- item `f(\n      - x 1)` 555', 1, ['555']},
	// [d12] GitHub: a tab after `-`, `*` or `3.` starts an item, and the span does not reach it.
	Para{'para `f(\n-\tx\n1)` 555', 2, ['`f( -\tx 1)`', '555']},
	Para{'para `f(\n*\tx\n1)` 555', 2, ['`f( *\tx 1)`', '555']},
	Para{'3.\ta `f(\n4. b 1)` 555', 1, ['`f( 4. b 1)`', '555']},
	// [d13] GitHub: three items, and no span.
	Para{'1.\n2. b `f(\n3. c 1)`', 2, ['`f( 3. c 1)`']},
	// [d14] GitHub: the paragraph goes on, with the span `f( *  1)` or `f( 1.  1)`.
	Para{'para `f(\n* \n1)`', 0, []},
	Para{'para `f(\n1. \n1)`', 0, []},
	// [d15] GitHub: spaces at the end of a quote's line stay in the span.
	Para{'> `f(1   \n> 2)`', 1, ['`f(1 2)`']},
	// [d16] GitHub: a lazy line's spaces stay in the span, `f(  1)` and `f(   1)`.
	Para{'- a `f(\n 1)`', 1, ['`f( 1)`']},
	Para{'> a `f(\n  1)`', 1, ['`f( 1)`']},
	// [d17] GitHub: an HTML block line after a table's rows starts the block.
	Para{'| a |\n|---|\n<div>\n`f(1)` 555', 3, ['`f(1)`', '555']},
	// [d18] GitHub: `>>` opens a quote in the quote, and the span does not reach it.
	Para{'> a `x\n>> y(1)` b', 1, ['`x y(1)`']},
	Para{'> a `x\n> > y(1)` b', 1, ['`x y(1)`']},
	// [d19] GitHub: a table in the item, with `a|b(1)` in its cell.
	Para{'- | h | i |\n  | - | - |\n  | `a\\|b(1)` | 2 |', 2, ['`a\\|b(1)`']},
	Para{'1. | h | i |\n   | - | - |\n   | `a\\|b(1)` | 2 |', 2, ['`a\\|b(1)`']},
	// [d20] GitHub: the item goes on, with the span `x = y(1)` or `x -- y(1)`.
	Para{'- a `x\n=\ny(1)` b', 0, []},
	Para{'1. a `x\n--\ny(1)` b', 0, []},
	// [d21] GitHub: `2.` starts a list, and the span does not reach it; after the table it starts
	// one too, its item holding the span `f(1 | 2)`.
	Para{'- a `f(\n2. b 1)` 555', 1, ['`f( 2. b 1)`', '555']},
	Para{'> a `f(\n2. b 1)` 555', 1, ['`f( 2. b 1)`', '555']},
	Para{'| a |\n|---|\n2. b `f(1 | 2)`', 2, []},
	// [d22] GitHub: an item that shows `1.`, and no number.
	Para{'para `f(\n000000001. x 1)` 555', 1, ['000000001', '555']},
	// [d23] GitHub: the item goes on, with the span `f( 161) x)` and 555.
	Para{'1. item `f(\n   161) x)` 555', 1, ['161', '555']},
	// [d24] GitHub: the paragraph goes on, with the span `f( <search> 1)` or `f( <!doc x> 1)`; and
	// `<source>` starts an HTML block, with no span.
	Para{'para `f(\n<search>\n1)` 555', 2, ['555']},
	Para{'para `f(\n<!doc x>\n1)` 555', 2, ['555']},
	Para{'para `f(\n<source>\n1)` 555', 2, ['`f( <source> 1)`', '555']},
])
// GitHub: the content of a fence in a quote is no span.
t.repo('quote_fence')
add(skill, '\n> ```\n> `f(1)\n> ```\n> 2)` 555\n')
t.expect('a_fence_in_a_quote_is_read_as_text', [missing('${skill}:5', '``f(1)`'), missing('${skill}:6',
	'555')])
// Mutants once filed as equivalent: each of these inputs tells one from the hook, and GitHub reads
// each as the hook does.
t.repo('gate_15_survivors')
t.paras('inputs_that_tell_the_gate_15_survivors_apart', [
	Para{'</span>\n`f(1)`', 0, []},
	Para{'<a b=>\n`f(1)`', 1, ['`f(1)`']},
	Para{'rev161, 555', 0, ['555']},
	Para{'>\n> 3. a `f(\n> 4. b 1)` 555', 2, ['555']},
	Para{'> a `f(1\nlazy   \n2)`', 2, ['`f(1 lazy    2)`']},
	Para{'***\n3. a `f(\n4. b 1)` 555', 2, ['555']},
	Para{'x </a `x> `f(1)`', 0, []},
])
// The flags of the diff hold against a user's git configuration: colour, an external diff program
// and other path prefixes would each hide every added line.
t.repo('git_config')
add(skill, 'Missed on: `u32(x) - 1` is 4294967295 there.\n')
for k, v in {
	'0': ['color.ui', 'always']
	'1': ['diff.external', 'true']
	'2': ['diff.noprefix', 'true']
	'3': ['diff.mnemonicPrefix', 'true']
} {
	os.setenv('GIT_CONFIG_KEY_${k}', v[0], true)
	os.setenv('GIT_CONFIG_VALUE_${k}', v[1], true)
}
for n in ['1', '3', '4'] {
	os.setenv('GIT_CONFIG_COUNT', n, true)
	t.expect('a_user_git_configuration_changes_nothing_${n}', [missing('${skill}:2',
		'`u32(x) - 1`'), missing('${skill}:2', '4294967295')])
}
os.unsetenv('GIT_CONFIG_COUNT')
println('usage')
t.repo('usage')
// Each refusal says why, on stderr; a panic or another message does not pass.
for name, args in {
	'no_arguments':     []string{}
	'two_arguments':    ['.', 'base']
	'no_outputs':       ['.', 'base', t.work + '/none']
	'a_base_not_there': ['.', 'nosuchrev', t.outs]
} {
	why := match name {
		'no_outputs' { 'check_claims: the outputs folder ${t.work}/none is not there' }
		'a_base_not_there' { 'check_claims: git diff nosuchrev failed' }
		else { 'check_claims: usage: check_claims.vsh' }
	}
	u := start(t.check, args)
	t.check('usage_${name}', u.code == 1 && u.out == '' && u.err.starts_with(why), 'exit ${u.code}; printed: ${u.out}; on stderr: ${u.err}')
}
// With no git to start, the check stops and says so rather than reading no added line.
os.mkdir_all(t.work + '/empty') or { panic(err) }
all_path := os.getenv('PATH')
os.setenv('PATH', t.work + '/empty', true)
g_out := start(t.check, ['.', 'base', t.outs])
os.setenv('PATH', all_path, true)
t.check('usage_no_git_on_path', g_out.code == 1 && g_out.out == ''
	&& g_out.err.contains('git is not on PATH'), 'exit ${g_out.code}; printed: ${g_out.out}; on stderr: ${g_out.err}')

os.chdir(t.work + '/..') or {}
os.rmdir_all(t.work) or {}
// The header's list of what is not counted keeps its word (header_problems says what that covers),
// and header_problems finds each fault of a header made to hold it.
hook_text := os.read_file(script) or { panic(err) }
real_problems := header_problems(hook_text.all_before('\nimport os'), os.read_file(@FILE) or {
	panic(err)
})
t.check('the_header_names_a_case_for_each_item', real_problems.len == 0, real_problems.join('; '))
no_tag := "t.expect('a_claim_with_its_output', [])\nt.paras('p_q_r_s', [\n])\n"
with_tag := "t.expect('a_claim_with_its_output', [])\nt.paras('p_q_r_s', [\n\t// [d1] GitHub: x\n\tPara{'a', 0, []},\n])\n"
bare_tag := "t.expect('a_claim_with_its_output', [])\nt.paras('p_q_r_s', [\n\t// [d1] GitHub: x\n])\n"
mut header_faults := []string{}
for c in [
	HeaderCase{'good', '// - A thing (a_claim_with_its_output).\n//   * Another [d1].', with_tag, []string{}},
	HeaderCase{'no_case', '// - A thing with no case', no_tag, [
		'names no case: A thing with no case',
	]},
	HeaderCase{'colon', '// - A head (a_claim_with_its_output): Another sentence.', no_tag, [
		'names no case: Another sentence.',
	]},
	HeaderCase{'no_bracket', '// - A thing [d7 here.', no_tag, ['names no case: A thing [d7 here.']},
	HeaderCase{'three_underscores', '// - A thing (a_b_c_x).', no_tag, [
		'names no case: A thing (a_b_c_x).',
		'a_b_c_x is no case',
	]},
	HeaderCase{'prefix', '// - The p_q_r_* and z_y_x_* cases (a_claim_with_its_output).', no_tag, [
		'z_y_x_ is no case',
	]},
	HeaderCase{'sub_item', '// - A thing (a_claim_with_its_output).\n//   * lower has no case.', no_tag, [
		'names no case: lower has no case.',
	]},
	HeaderCase{'tag_with_no_case', '// - A thing [d9].', no_tag, ['[d9] marks no case']},
	HeaderCase{'case_with_no_item', '// - A thing (a_claim_with_its_output).', with_tag, [
		'[d1] is in no item',
	]},
	HeaderCase{'tag_with_no_para', '// - A thing [d1].', bare_tag, ['[d1] marks no case']},
	HeaderCase{'no_list', '// Nothing', no_tag, ['no item read']},
	HeaderCase{'capital_after', '// - A thing (a_claim_with_its_output) and a_b_c_dX.', no_tag, []string{}},
	HeaderCase{'tag_with_no_digit', '// - A thing [d].', no_tag, ['names no case: A thing [d].']},
	HeaderCase{'no_space', '// - A thing (a_claim_with_its_output).XY has no case.', no_tag, []string{}},
	HeaderCase{'not_outputs', '// - A thing with no case\n// Not outputs: x (a_claim_with_its_output).', no_tag, ['names no case: A thing with no case']},
	HeaderCase{'span_first', '// - A thing (a_claim_with_its_output). `P-1` counts.', no_tag, [
		'names no case: `P-1` counts.',
	]},
] {
	got := header_problems(if c.name == 'no_list' {
		c.header
	} else {
		'// What is not counted\n' + c.header + '\n//\n'
	}, c.cases)
	if got != c.want {
		header_faults << '${c.name}: ${got}, expected ${c.want}'
	}
}
t.check('the_header_check_finds_each_fault', header_faults.len == 0, header_faults.join('; '))
println('=== check_claims: ${t.n - t.fails} passed, ${t.fails} failed ===')
if t.fails > 0 {
	exit(1)
}
