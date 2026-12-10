#!/usr/bin/env -S v

// check_claims: fails when a value or an expression that a change adds to the skills, the miss
// corpus or the reference page stands in no line of a file of the outputs folder (rev 164). Any
// such file counts, the probe programs included, and a token is matched as text.
// CONTRIBUTING.md says which revs need it: those whose "Missed on" text or corpus rows state values
// or types.
//
// Usage: v hooks/check_claims.vsh <checkout> <base> <outputs-folder>
//   <checkout>        a checkout of the review-tools repo (main clone or worktree)
//   <base>            the commit the change starts from: the lines read are those that
//                     `git diff <base>` adds in the working tree, committed or not.
//   <outputs-folder>  the folder of the rev's probes and outputs, such as reference/probes/rev164
//
// The files read: skills/<name>/SKILL.md, reference/code-review-misses.md and
// reference/code-review-reference.html.
//
// The tokens:
// - a span of code that holds a digit, a `(`, or an operator of up to three characters between
//   two spaces. In a skill and the table a span is what CommonMark pairs: a run of backticks and
//   the next run of the same length (a_span_of_two_backticks,
//   a_table_row_pairs_runs_of_the_same_length, a_run_closes_only_at_a_run_of_its_length,
//   a_space_at_one_end_stays, spaces_at_the_end_of_a_line_stay_in_a_span). Before a span opens, a
//   backslash escapes the character after it (a_backslash_escapes_a_backtick), and raw HTML or an
//   autolink takes the backticks it holds (raw_html_and_an_autolink_take_a_backtick). In the page
//   a span is the text between a <code> tag, with attributes or not, and </code>
//   (a_code_tag_with_attributes_is_a_span);
// - outside the spans (and in the page outside its tags), a run of three or more digits, with
//   underscores between them.
// In the page, spans and the text outside them are decoded first with `encoding.html`, named and
// numeric references both (page_named_and_numeric_entities,
// a_page_line_and_a_table_row_with_several_tokens).
// The table and the page are read line by line, a row of the table cell by cell: a span does not
// cross a `|`, and `\|` is a `|`, in a span too, as GitHub renders it
// (a_corpus_row_is_read_by_cells).
// A skill is read in blocks (`block_claims`): a span and a `rev` with its number run across the
// lines of a block, and a token counts once, at the last added line it touches, in whichever hunk
// that line is (a_span_and_a_rev_across_a_line_break_and_blocks_that_stop_them,
// a_span_runs_across_any_number_of_lines_of_its_block, a_window_that_starts_inside_a_span,
// a_span_closed_on_an_unchanged_line_below_counts, a_claim_on_two_added_lines_counts_at_the_last,
// a_span_across_two_hunks_counts_once, and the a_block_starts_at_a_* and numbered-item cases).
// The blocks follow CommonMark 0.31.2 and GFM tables: a heading is one line, and `#` with no space
// after it starts none (a_heading_is_one_line, a_hash_with_no_space_after_it_starts_no_heading);
// a `>` line ends a paragraph, the lines of a quote lose their markers and are one block with a
// lazy line after them (a_quote_ends_a_paragraph_and_its_lines_are_one_block,
// a_lazy_continuation_stays_in_its_item); a table, a header row and a delimiter row with as many
// cells, is read as the corpus table is, and without its delimiter row the lines are a paragraph
// (a_table_in_a_skill_is_read_by_cells); a setext underline and a thematic break end a paragraph;
// an HTML block holds no span, ends a paragraph unless it
// is of type 7, and ends where its type says (html_blocks_of_each_kind). Where GitHub departs
// from the spec, GitHub is followed where a line that is only `<pre/>`, `<script/>`, `<style/>` or
// `<textarea/>` starts an HTML block; and `\|` is a `|` in a span of a table cell, as the GFM spec
// says (blocks_as_commonmark_and_gfm_read_them). Where else GitHub departs from the spec, the hook
// follows the spec, and the list below names some of those places. Every case of
// raw_html_as_commonmark_reads_it and blocks_as_commonmark_and_gfm_read_them was rendered by
// GitHub (gates 15 to 17) and agrees, but for a table in a fence, whose content is read as text
// (the_content_of_a_fence_is_read_as_text).
// Each token must stand, as text, in some line of a file directly in the outputs folder.
//
// What is not counted, or is read otherwise than GitHub reads it (CONTRIBUTING.md points here).
// The hook approximates GitHub's reading: this list holds some of the differences that reviews
// found (gates 13 to 19), and others exist. Each sentence of an item names the case of
// tests/check_claims/run.vsh that shows it, or a tag [dN] that marks its cases in
// named_differences_from_github, where GitHub's reading stands beside each case; the case
// the_header_names_a_case_for_each_item checks both. A case found later is added here with its
// test. The span comparison with md4c over every skill (gate 15) found no difference beyond these.
// - The adversarial-review skill, which holds process text only, the data copy of the corpus,
//   which holds the table's rows again, a skill in a folder whose name starts with a dot or in a
//   folder below a skill's, any other file of a skill's folder, and a skill git does not track
//   (the_skills_the_table_and_the_page_with_code_spans_decoded). An output is read whether git
//   tracks it or not (a_claim_with_its_output: the outputs folder there is in no repo).
// - What CommonMark and GitHub read otherwise and the blocks do not model:
//   * Indented code is read as text
//     (indented_code_is_read_as_text_and_an_html_block_holds_no_span), and so is the content of a
//     fence, whose lines are no code span (the_content_of_a_fence_is_read_as_text).
//   * A fence is a line that starts with three backticks, also with a backtick in its info string
//     [d1]; a line of `~~~` is none [d2], and any such line closes a fence, whatever its length
//     [d3].
//   * In a block that began with a numbered item, any numbered line starts a block
//     (in_a_numbered_item_any_numbered_line_starts_a_block), also one indented under the item,
//     where GitHub goes on with the item [d23].
//   * Inside a quote, or on a lazy line after one, a fence is read as text
//     (a_fence_in_a_quote_is_read_as_text), and so are an HTML block [d4], a table [d5] and a
//     setext underline [d6].
//   * A cell past the header's count is read, where GitHub drops it [d7].
//   * A link reference definition is read as text, so a backtick in it can open a span [d8], and
//     so are a link's destination, title and label [d9].
//   * Character references are not decoded in a skill [d10], nor in the table
//     (a_corpus_entity_is_not_decoded).
//   * A line indented four columns or by a tab inside a paragraph or an item can still start a
//     block [d11].
//   * A tab after a list marker starts no item [d12], and neither does a numbered item with
//     nothing after its marker [d13]; a marker with only spaces after it does start one inside a
//     paragraph, where GitHub goes on with the paragraph [d14].
//   * Spaces at the end of a line marked `>` are dropped [d15], and so are the spaces at the start
//     of a lazy line, inside a span too [d16].
//   * An HTML block line after a table's rows is read as a row [d17].
//   * A line of `<search>` or a lowercase declaration (`<!doc x>`) starts an HTML block, where
//     GitHub goes on with the paragraph, and `<source>` starts none, where GitHub starts one [d24].
//   * The blocks keep no container: a deeper quote is joined to the quote it stands in [d18]; a
//     table whose header row stands on a list marker's line is read as a paragraph [d19]; a `=`
//     or `--` line after a list item's text ends the block as an underline, where GitHub goes on
//     with the item [d20]; a numbered item other than 1 after a list item, a quote or a table
//     goes on with the block, where GitHub starts a list [d21]; and the number of a list marker
//     counts as a number, so `000000001.` is one where GitHub shows `1.` [d22].
// - A token that a removed line of the same hunk held: an edited line counts only what it gained
//   (an_edited_line_counts_only_the_tokens_it_gained, an_edited_line_counts_what_it_gained,
//   an_edit_of_two_lines_counts_neither_old_token). A
//   token removed in another hunk still counts
//   (a_token_removed_in_one_hunk_counts_where_another_adds_it).
// - A run of digits that is part of a word or of a number with a dot, follows `rev ` or `revs `
//   in any case, or a rev after `, `, ` to `, ` and ` or `-`, follows `#` or the word `PR`, `RFC`
//   or `comment`, follows a `-` after a lowercase letter (an id such as `issuecomment-4814790748`)
//   or `pull/`, `issues/` or `discussions/`, or is the year of a date written NNNN-NN-NN
//   (three_digits_or_more_not_a_rev_a_date_or_part_of_a_word,
//   underscores_letters_dots_and_the_word_rev, revs_prs_and_ids_are_no_claims,
//   only_a_whole_year_month_day_is_a_date). `P-256`, `range/101` and `-500` count
//   (a_value_after_an_uppercase_letter_or_a_slash_counts).
// - A span that reads as a commit hash: 7 to 40 lowercase hex digits with a digit and a letter
//   (a_commit_hash_span_is_no_claim, a_hash_has_7_to_40_hex_digits_and_a_letter).
// - Outside a span, a hex number (`0x1234_5678`) and an exponent (`2e100`); a number grouped
//   with commas is seen as its groups
//   (hex_and_exponent_are_not_seen_and_a_grouped_number_is_seen_by_group).
// - A token that an output holds inside a longer text, `256` in `1256`
//   (a_number_inside_a_longer_one_passes), or that a probe program holds
//   (any_other_file_is_an_output).
// - A token listed in not_claims.txt, one per line: the token, a tab, and the reason
//   (allowed_tokens). A line with no reason is refused
//   (an_allowed_token_with_no_reason_is_refused).
// Not outputs: claims.md, the claims table that repeats the claims, not_claims.txt, and a file in
// a folder below (the_claims_table_is_no_output, a_file_in_a_folder_below_is_no_output).
//
// Prints `<file>:<line>: no file of the outputs folder holds <token>` for each token, spans with
// their backticks, and exits 1 when there is any; else prints nothing and exits 0. Missing
// arguments, a missing folder, no git, or a base git cannot diff against: the reason on stderr,
// exit 1.
import os
import encoding.html

const usage = 'usage: check_claims.vsh <checkout> <base> <outputs-folder>'
const md_rel = 'reference/code-review-misses.md'
const html_rel = 'reference/code-review-reference.html'
const process_skill = 'skills/adversarial-review/SKILL.md'
const operator_chars = '+-*/%&|^<>=!:~'
const allow_name = 'not_claims.txt'
const not_outputs = ['claims.md', allow_name]
// The characters other than letters and digits that the local part of an email autolink may hold.
const email_chars = ".!#$%&'*+/=?^_`{|}~-"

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

fn fail(message string) {
	eprintln('check_claims: ${message}')
	exit(1)
}

// is_read reports whether the diff path `file` is one of the files whose added lines are read.
fn is_read(file string) bool {
	if file in [md_rel, html_rel] {
		return true
	}
	parts := file.split('/')
	return parts.len == 3 && parts[0] == 'skills' && parts[2] == 'SKILL.md'
		&& !parts[1].starts_with('.') && file != process_skill
}

// A span of code: its content, and where its opening delimiter starts and its closing delimiter
// ends (the index of its last character) in the text it came from.
struct Span {
	text  string
	start int
	end   int
}

// page_spans returns the spans of `text` between each `<code>` tag, with attributes or not, and
// the next `</code>`, and `text` with each span, its tags included, blanked out with spaces, so
// that an index in the one is an index in the other. A `<code>` with no `</code>` after it opens
// no span and stays; `<codex>` is no code tag.
fn page_spans(text string) ([]Span, string) {
	tag_close := '</code>'
	mut spans := []Span{}
	mut outside := text.bytes()
	mut from := 0
	for from < text.len {
		at := from + (text[from..].index('<code') or { break })
		name_end := at + '<code'.len
		if name_end < text.len && text[name_end] != `>` && !text[name_end].is_space() {
			from = name_end
			continue
		}
		start := name_end + (text[name_end..].index('>') or { break }) + 1
		length := text[start..].index(tag_close) or { break }
		spans << Span{text[start..start + length], at, start + length + tag_close.len - 1}
		for i in at .. start + length + tag_close.len {
			outside[i] = ` `
		}
		from = start + length + tag_close.len
	}
	return spans, outside.bytestr()
}

// code_spans returns the code spans of `text`, Markdown, as CommonMark pairs them: a run of
// backticks opens a span that the next run of the same length closes, and a run with no such run
// after it is text. Before a span opens, a backslash escapes the character after it, and raw HTML
// or an autolink (`raw_html_end`) takes the backticks it holds. The content of a span loses one
// space at each end when it has one at both and is not all spaces. The second result is `text`
// with each span, its backticks included, blanked out with spaces. The corpus table and the
// skills are both read with it.
fn code_spans(text string) ([]Span, string) {
	mut spans := []Span{}
	mut outside := text.bytes()
	mut p := 0
	for p < text.len {
		if text[p] == `\\` {
			p += 2
			continue
		}
		if text[p] == `<` {
			end := raw_html_end(text, p)
			p = if end > 0 { end } else { p + 1 }
			continue
		}
		if text[p] != `\`` {
			p++
			continue
		}
		n := backtick_run(text, p)
		mut q := p + n
		mut close := -1
		for q < text.len {
			if text[q] != `\`` {
				q++
				continue
			}
			m := backtick_run(text, q)
			if m == n {
				close = q
				break
			}
			q += m
		}
		if close < 0 {
			p += n
			continue
		}
		mut inner := text[p + n..close]
		if inner.len >= 2 && inner[0] == ` ` && inner[inner.len - 1] == ` `
			&& inner.trim_space() != '' {
			inner = inner[1..inner.len - 1]
		}
		spans << Span{inner, p, close + n - 1}
		for k in p .. close + n {
			outside[k] = ` `
		}
		p = close + n
	}
	return spans, outside.bytestr()
}

// is_tag_name_char reports whether `c` may stand in a tag name after its first letter.
fn is_tag_name_char(c u8) bool {
	return c.is_letter() || c.is_digit() || c == `-`
}

// raw_html_end returns the index just past the raw HTML or the autolink that starts at `i` in
// `text`, or -1 when none starts there. It reads them as CommonMark 0.31.2 defines them
// (sections 6.5 and 6.6): an autolink, a URI with a scheme or an email address in `<` and `>`; a
// comment, a processing instruction, a declaration or a CDATA section; an open tag with its
// attributes, quoted values included; a closing tag.
fn raw_html_end(text string, i int) int {
	rest := text[i..]
	for s in ['<!-->', '<!--->'] {
		if rest.starts_with(s) {
			return i + s.len
		}
	}
	for pair in [['<!--', '-->'], ['<?', '?>'], ['<![CDATA[', ']]>']] {
		if rest.starts_with(pair[0]) {
			at := rest[pair[0].len..].index(pair[1]) or { return -1 }
			return i + pair[0].len + at + pair[1].len
		}
	}
	if rest.len > 2 && rest[1] == `!` && rest[2].is_letter() {
		at := rest.index('>') or { return -1 }
		return i + at + 1
	}
	if end := autolink_end(rest) {
		return i + end
	}
	mut k := 1
	closing := rest.len > 1 && rest[1] == `/`
	if closing {
		k++
	}
	if k >= rest.len || !rest[k].is_letter() {
		return -1
	}
	for k < rest.len && is_tag_name_char(rest[k]) {
		k++
	}
	if closing {
		for k < rest.len && rest[k].is_space() {
			k++
		}
		return if k < rest.len && rest[k] == `>` { i + k + 1 } else { -1 }
	}
	for {
		mut w := k
		for w < rest.len && rest[w].is_space() {
			w++
		}
		if w < rest.len && rest[w] == `>` {
			return i + w + 1
		}
		if w + 1 < rest.len && rest[w] == `/` && rest[w + 1] == `>` {
			return i + w + 2
		}
		// An attribute needs whitespace before it, and a name.
		if w == k || w >= rest.len
			|| !(rest[w].is_letter() || rest[w] in [`_`, `:`]) {
			return -1
		}
		k = w
		for k < rest.len && (rest[k].is_letter() || rest[k].is_digit()
			|| rest[k] in [`_`, `.`, `:`, `-`]) {
			k++
		}
		mut v := k
		for v < rest.len && rest[v].is_space() {
			v++
		}
		if v >= rest.len || rest[v] != `=` {
			continue
		}
		v++
		for v < rest.len && rest[v].is_space() {
			v++
		}
		if v >= rest.len {
			return -1
		}
		if rest[v] in [`"`, `'`] {
			q := rest[v]
			at := rest[v + 1..].index_u8(q)
			if at < 0 {
				return -1
			}
			k = v + 1 + at + 1
		} else {
			start := v
			for v < rest.len && !rest[v].is_space() && rest[v] !in [`"`, `'`, `=`, `<`, `>`, `\``] {
				v++
			}
			if v == start {
				return -1
			}
			k = v
		}
	}
	return -1
}

// autolink_end returns the length of the autolink that `rest` starts with: `<`, a scheme of 2 to
// 32 characters, `:`, no space, `<` or `>`, then `>`; or `<`, an email address, `>`.
fn autolink_end(rest string) ?int {
	close := rest.index_u8(`>`)
	if close < 0 {
		return none
	}
	inner := rest[1..close]
	colon := inner.index_u8(`:`)
	if colon >= 2 && colon <= 32 && inner[0].is_letter()
		&& inner[..colon].bytes().all(it.is_letter() || it.is_digit() || it in [`+`, `.`, `-`])
		&& !inner.bytes().any(it <= ` ` || it == `<`) {
		return close + 1
	}
	at := inner.index_u8(`@`)
	if at > 0 && at < inner.len - 1
		&& inner[..at].bytes().all(it.is_letter() || it.is_digit() || email_chars.index_u8(it) >= 0)
		&& inner[at + 1..].split('.').all(is_domain_label(it)) {
		return close + 1
	}
	return none
}

// is_domain_label reports whether `s` is a label of an email address's domain: 1 to 63 letters,
// digits and `-`, with no `-` at either end.
fn is_domain_label(s string) bool {
	return s.len > 0 && s.len <= 63 && s[0] != `-` && s[s.len - 1] != `-`
		&& s.bytes().all(it.is_letter() || it.is_digit() || it == `-`)
}

// decode replaces every HTML character reference of `text`, named or numeric, with the character
// it stands for, as `encoding.html` reads them.
fn decode(text string) string {
	return html.unescape(text, all: true)
}

// blank_tags returns `text` with every `<...>` blanked out with spaces.
fn blank_tags(text string) string {
	mut out := text.bytes()
	mut from := 0
	for from < text.len {
		at := text[from..].index('<') or { break }
		end := text[from + at..].index('>') or { break }
		for i in from + at .. from + at + end + 1 {
			out[i] = ` `
		}
		from = from + at + end + 1
	}
	return out.bytestr()
}

// is_hash reports whether `s` reads as a commit hash: 7 to 40 lowercase hex digits, a digit and
// a letter among them.
fn is_hash(s string) bool {
	return s.len >= 7 && s.len <= 40 && s.bytes().all(it.is_digit() || (it >= `a` && it <= `f`))
		&& s.bytes().any(it.is_digit()) && s.bytes().any(it.is_letter())
}

// is_claim_span reports whether the span text `s` holds a digit, a `(`, or an operator: a word of
// one to three operator characters with a word before it and after it. A commit hash is none.
fn is_claim_span(s string) bool {
	if is_hash(s) {
		return false
	}
	if s.contains('(') || s.bytes().any(it.is_digit()) {
		return true
	}
	words := s.split(' ')
	for i, w in words {
		if i > 0 && i < words.len - 1 && w.len in [1, 2, 3]
			&& w.bytes().all(operator_chars.index_u8(it) >= 0) {
			return true
		}
	}
	return false
}

// is_date_tail reports whether `text` starts with `-NN-NN`, the rest of a date after its year.
fn is_date_tail(text string) bool {
	return text.len >= 6 && text[0] == `-` && text[1].is_digit() && text[2].is_digit()
		&& text[3] == `-` && text[4].is_digit() && text[5].is_digit()
}

struct Num {
	token string
	start int
}

// after_word reports whether `lead`, text with no space at its end, ends in the word `word`,
// matched without case, with no letter before it.
fn after_word(lead string, word string) bool {
	return lead.to_lower().ends_with(word)
		&& (lead.len == word.len || !lead[lead.len - word.len - 1].is_letter())
}

// numbers_of returns the bare numbers of `text` that count as claims (see the header), each with
// where it starts. A number after the word `rev` or `revs` is a rev, also across a line break,
// and so is a number that follows a rev after `, `, ` to `, ` and ` or `-`. A number after `#`,
// the word `PR`, `RFC` or `comment`, after a `-` that follows a lowercase letter, or after
// `pull/`, `issues/` or `discussions/` is an id.
fn numbers_of(text string) []Num {
	mut out := []Num{}
	mut i := 0
	mut rev_end := -1
	for i < text.len {
		if !text[i].is_digit() {
			i++
			continue
		}
		start := i
		for i < text.len && (text[i].is_digit()
			|| (text[i] == `_` && i + 1 < text.len && text[i + 1].is_digit())) {
			i++
		}
		token := text[start..i]
		before := if start > 0 { text[start - 1] } else { ` ` }
		after := if i < text.len { text[i] } else { ` ` }
		in_word := before.is_letter() || before in [`_`, `.`] || after.is_letter()
			|| after == `_` || (after == `.` && i + 1 < text.len && text[i + 1].is_digit())
		lead := text[..start].trim_right(' ')
		is_rev := (lead.len < start && (after_word(lead, 'rev') || after_word(lead, 'revs')))
			|| (rev_end >= 0 && text[rev_end..start] in [', ', ' to ', ' and ', '-'])
		if is_rev {
			rev_end = i
		}
		is_id := before == `#`
			|| (lead.len < start && ['pr', 'rfc', 'comment'].any(after_word(lead, it)))
			|| (before == `-` && start >= 2 && text[start - 2] >= `a` && text[start - 2] <= `z`)
			|| (before == `/` && ['pull', 'issues', 'discussions'].any(after_word(text[..start - 1], it)))
		if token.replace('_', '').len < 3 || in_word || is_rev || is_id
			|| (token.len == 4 && is_date_tail(text[i..])) {
			continue
		}
		out << Num{token, start}
	}
	return out
}

// split_cells returns the cells of `row`, a row of a GFM table: the text between its `|` that no
// backslash escapes, with a `|` at either end of the row dropped, and each `\|` made a `|`, in a
// span of code too.
fn split_cells(row string) []string {
	mut r := row.trim_space()
	if r.starts_with('|') {
		r = r[1..]
	}
	if r.ends_with('|') && !r.ends_with('\\|') {
		r = r[..r.len - 1]
	}
	mut cells := []string{}
	mut cell := []u8{}
	mut k := 0
	for k < r.len {
		if r[k] == `\\` && k + 1 < r.len && r[k + 1] == `|` {
			cell << `|`
			k += 2
			continue
		}
		if r[k] == `|` {
			cells << cell.bytestr()
			cell = []u8{}
		} else {
			cell << r[k]
		}
		k++
	}
	cells << cell.bytestr()
	return cells
}

// is_delimiter_row reports whether `s` is the delimiter row of a GFM table: a `|`, and cells
// of one or more `-` each, with a `:` at either end or not.
fn is_delimiter_row(s string) bool {
	return s.contains('|') && split_cells(s).all(is_delimiter_cell(it.trim_space()))
}

fn is_delimiter_cell(c string) bool {
	mut d := c
	if d.starts_with(':') {
		d = d[1..]
	}
	if d.ends_with(':') {
		d = d[..d.len - 1]
	}
	return d.len > 0 && d.bytes().all(it == `-`)
}

// starts_table reports whether `lines[j]` is the header row of a GFM table: a line that starts no
// other block, a `|` in it or not, and after it a delimiter row with as many cells that starts no
// block either (`- | -` is an item, as GitHub reads it).
fn starts_table(lines []string, j int) bool {
	if j + 1 >= lines.len {
		return false
	}
	head, delimiter := lines[j].trim_space(), lines[j + 1].trim_space()
	return head != '' && !head.starts_with('```') && !starts_block(head, head)
		&& is_delimiter_row(delimiter) && !starts_block(delimiter, head)
		&& split_cells(head).len == split_cells(delimiter).len
}

// row_tokens returns the claims of `row`, a row of a table, cell by cell: the spans of code of a
// cell, with their backticks, then its bare numbers.
fn row_tokens(row string) []string {
	mut out := []string{}
	for cell in split_cells(row) {
		spans, outside := code_spans(cell)
		for s in spans {
			if is_claim_span(s.text) {
				out << '`${s.text}`'
			}
		}
		for n in numbers_of(outside) {
			out << n.token
		}
	}
	return out
}

// line_tokens returns the claims of `text`, one line of the corpus table or the page: the spans
// of code, with their backticks, then the bare numbers. In the page both are decoded first. A
// line of the corpus that starts with `|` is a row of its table (`row_tokens`).
fn line_tokens(file string, text string) []string {
	page := file == html_rel
	if !page && text.trim_space().starts_with('|') {
		return row_tokens(text)
	}
	spans, outside := if page { page_spans(text) } else { code_spans(text) }
	mut out := []string{}
	for span in spans {
		inner := if page { decode(span.text) } else { span.text }
		if is_claim_span(inner) {
			out << '`${inner}`'
		}
	}
	for n in numbers_of(if page { decode(blank_tags(outside)) } else { outside }) {
		out << n.token
	}
	return out
}

// numbered_item returns the number of the trimmed line `l` when it starts an item of a numbered
// list (`N.` or `N)`, N of 1 to 9 digits, and a space), else ''.
fn numbered_item(l string) string {
	rest := l.trim_left('0123456789')
	digits := l.len - rest.len
	if digits >= 1 && digits <= 9 && (rest.starts_with('. ') || rest.starts_with(') ')) {
		return l[..digits]
	}
	return ''
}

// is_heading reports whether the trimmed line `l` is an ATX heading: one to six `#`, then a space,
// a tab or the end of the line.
fn is_heading(l string) bool {
	n := l.len - l.trim_left('#').len
	return n >= 1 && n <= 6 && (n == l.len || l[n] in [` `, `\t`])
}

// unquote returns the line `l`, trimmed on the left, without the `>` markers of the quotes it
// stands in, each with the space after it.
fn unquote(l string) string {
	mut r := l.trim_left(' \t')
	for r.starts_with('>') {
		r = r[1..]
		if r.starts_with(' ') {
			r = r[1..]
		}
		r = r.trim_left(' \t')
	}
	return r
}

// The tag names that start an HTML block of type 6 (CommonMark 0.31.2, section 4.6).
const html_block_tags = ['address', 'article', 'aside', 'base', 'basefont', 'blockquote', 'body',
	'caption', 'center', 'col', 'colgroup', 'dd', 'details', 'dialog', 'dir', 'div', 'dl', 'dt',
	'fieldset', 'figcaption', 'figure', 'footer', 'form', 'frame', 'frameset', 'h1', 'h2', 'h3',
	'h4', 'h5', 'h6', 'head', 'header', 'hr', 'html', 'iframe', 'legend', 'li', 'link', 'main',
	'menu', 'menuitem', 'nav', 'noframes', 'ol', 'optgroup', 'option', 'p', 'param', 'search',
	'section', 'summary', 'table', 'tbody', 'td', 'tfoot', 'th', 'thead', 'title', 'tr', 'track',
	'ul']
const html_raw_tags = ['pre', 'script', 'style', 'textarea']

// html_block_kind returns the type, 1 to 7, of the HTML block that the trimmed line `l` starts,
// as CommonMark 0.31.2 defines them (section 4.6), or 0 when it starts none. GitHub reads some
// lines otherwise; for a line that is only `<pre/>`, `<script/>`, `<style/>` or `<textarea/>`
// GitHub is followed (see the comment below).
fn html_block_kind(l string) int {
	if !l.starts_with('<') {
		return 0
	}
	low := l.to_lower()
	for name in html_raw_tags {
		rest := low[1..]
		if rest.starts_with(name) {
			after := rest[name.len..]
			if after == '' || after[0] in [` `, `\t`, `>`] {
				return 1
			}
		}
	}
	if l.starts_with('<!--') {
		return 2
	}
	if l.starts_with('<?') {
		return 3
	}
	if l.len > 2 && l[1] == `!` && l[2].is_letter() {
		return 4
	}
	if l.starts_with('<![CDATA[') {
		return 5
	}
	from := if l.starts_with('</') { 2 } else { 1 }
	if from >= l.len || !l[from].is_letter() {
		return 0
	}
	mut k := from
	for k < l.len && is_tag_name_char(l[k]) {
		k++
	}
	name := low[from..k]
	after := l[k..]
	if name in html_block_tags
		&& (after == '' || after[0] in [` `, `\t`, `>`] || after.starts_with('/>')) {
		return 6
	}
	if _ := autolink_end(l) {
		return 0
	}
	// The spec leaves the four tags of type 1 out of type 7; GitHub starts a block at a line that
	// is only one of them, self-closed (`<pre/>`, `<script/>`, `<style/>`, `<textarea/>`), and that is
	// followed here. GitHub's reading of `<search>`, `<source>` and a
	// lowercase declaration is not (the header names them).
	end := raw_html_end(l, 0)
	if end > 0 && l[end..].trim_space() == '' {
		return 7
	}
	return 0
}

// html_block_ends reports whether the line `l` ends an HTML block of type `kind`, 1 to 5; blocks of
// types 6 and 7 end at a blank line.
fn html_block_ends(kind int, l string) bool {
	low := l.to_lower()
	return match kind {
		1 { html_raw_tags.any(low.contains('</${it}>')) }
		2 { l.contains('-->') }
		3 { l.contains('?>') }
		4 { l.contains('>') }
		5 { l.contains(']]>') }
		else { false }
	}
}

// is_rule reports whether the trimmed line `l` is a thematic break: three or more `-`, `*` or `_`,
// all the same, with spaces or tabs between them or not.
fn is_rule(l string) bool {
	s := l.replace(' ', '').replace('\t', '')
	return s.len >= 3 && s[0] in [`-`, `*`, `_`] && s.bytes().all(it == s[0])
}

// is_setext reports whether the trimmed line `l` underlines a setext heading: one or more `=`, or
// one or more `-`, and nothing else.
fn is_setext(l string) bool {
	return l != '' && (l.bytes().all(it == `=`) || l.bytes().all(it == `-`))
}

// starts_block reports whether `l`, a line trimmed on the left, starts a block of its own inside
// a block whose first content is `first`: a heading, a thematic break, a quote, an item with the
// marker `-`, `*` or `+`, and a numbered item numbered 1 or inside a block that began with a
// numbered item. As in CommonMark, any other number does not end a paragraph, so a wrapped line
// such as `161) holds` stays in it.
fn starts_block(l string, first string) bool {
	if is_heading(l) || is_rule(l) || l.starts_with('>') || l.starts_with('- ')
		|| l.starts_with('* ') || l.starts_with('+ ') {
		return true
	}
	n := numbered_item(l)
	return n != '' && (n.trim_left('0') == '1' || numbered_item(first) != '')
}

// A claim of a skill and the lines it touches, counted from 0.
struct Claim {
	token string
	first int
	last  int
}

// backtick_run returns how many backticks stand at `i` in `text`.
fn backtick_run(text string, i int) int {
	mut n := 0
	for i + n < text.len && text[i + n] == `\`` {
		n++
	}
	return n
}

// block_claims returns the claims of `lines`, a skill. Its lines are cut into blocks: a block
// ends at a blank line or a fence line, which belong to none, and at a line that `starts_block`
// or `starts_table` starts. A heading is a block of one line. A block that starts with `>` is a
// quote: its lines lose their markers (`unquote`), a line that keeps none stays in it, and a line
// with nothing after its markers ends it. A table is read row by row (`row_tokens`), each row at
// its line. The lines of any other block are trimmed on the left and joined by spaces, and
// `code_spans` reads that text. A span is a claim when `is_claim_span` says so; a number outside
// the spans is one when `numbers_of` says so. Each claim has the first and the last line it
// touches.
fn block_claims(lines []string) []Claim {
	mut out := []Claim{}
	mut i := 0
	for i < lines.len {
		first := lines[i].trim_space()
		quote := first.starts_with('>')
		head := unquote(first).trim_space()
		if first == '' || first.starts_with('```') || head == '' {
			i++
			continue
		}
		kind := if quote { 0 } else { html_block_kind(first) }
		if kind > 0 {
			// Raw HTML: no span, and each line's numbers at that line.
			mut j := i
			for j < lines.len {
				l := lines[j].trim_space()
				if kind >= 6 && l == '' {
					break
				}
				for num in numbers_of(l) {
					out << Claim{num.token, j, j}
				}
				j++
				if kind <= 5 && html_block_ends(kind, l) {
					break
				}
			}
			i = j
			continue
		}
		if !quote && starts_table(lines, i) {
			mut j := i
			for j < lines.len {
				l := lines[j].trim_space()
				if l == '' || l.starts_with('```') || (j > i + 1 && starts_block(l, head)) {
					break
				}
				for token in row_tokens(l) {
					out << Claim{token, j, j}
				}
				j++
			}
			i = j
			continue
		}
		mut starts := []int{}
		mut text := ''
		mut j := i
		for j < lines.len {
			raw := lines[j].trim_space()
			if raw == '' || raw.starts_with('```') {
				break
			}
			marked := quote && raw.starts_with('>')
			l := if marked { unquote(raw) } else { lines[j].trim_left(' \t') }
			if j > i {
				if !quote && is_setext(raw) {
					// The underline ends the paragraph, a heading now, and holds no token.
					j++
					break
				}
				if (marked && l.trim_space() == '') || is_heading(head) || is_rule(head)
					|| starts_block(l, head) || (!quote && (starts_table(lines, j)
					|| html_block_kind(raw) in [1, 2, 3, 4, 5, 6])) {
					break
				}
				text += ' '
			}
			starts << text.len
			text += l
			j++
		}
		line_at := fn [starts, i] (pos int) int {
			mut k := starts.len - 1
			for k > 0 && starts[k] > pos {
				k--
			}
			return i + k
		}
		spans, outside := code_spans(text)
		for s in spans {
			if is_claim_span(s.text) {
				out << Claim{'`${s.text}`', line_at(s.start), line_at(s.end)}
			}
		}
		for num in numbers_of(outside) {
			l := line_at(num.start)
			out << Claim{num.token, l, l}
		}
		i = j
	}
	return out
}

// One hunk of the diff: the lines it removes (their numbers in the base's file, from 0, and their
// text) and the lines it adds (their numbers in the working tree's file, from 0, and their text).
struct Hunk {
mut:
	old_lines []int
	old_text  []string
	new_lines []int
	new_text  []string
}

// touched returns the last of `lines`, sorted from low to high, that `c` touches, or -1.
fn touched(c Claim, lines []int) int {
	mut lo, mut hi := 0, lines.len
	for lo < hi {
		mid := (lo + hi) / 2
		if lines[mid] <= c.last {
			lo = mid + 1
		} else {
			hi = mid
		}
	}
	if lo > 0 && lines[lo - 1] >= c.first {
		return lines[lo - 1]
	}
	return -1
}

if os.args.len < 4 {
	fail(usage)
}
root := os.args[1]
base_rev := os.args[2]
folder := os.args[3]
if !os.is_dir(folder) {
	fail('the outputs folder ${folder} is not there')
}
git_exe := os.find_abs_path_of_executable('git') or {
	fail('git is not on PATH')
	exit(1)
}

// The allowed tokens, and the problems of the allow file.
mut allowed := map[string]bool{}
mut problems := []string{}
allow_text := os.read_file(os.join_path(folder, allow_name)) or { '' }
for i, line in allow_text.split_into_lines() {
	if line.trim_space() == '' {
		continue
	}
	tab := line.index('\t') or { -1 }
	if tab < 0 || line[tab + 1..].trim_space() == '' {
		problems << '${allow_name}:${i + 1} gives no reason after a tab'
		continue
	}
	allowed[line[..tab]] = true
}
if problems.len > 0 {
	println(problems.join('\n'))
	exit(1)
}

// Every line of every output, joined: a token holds no line break, so it stands in the joined
// text exactly when it stands in one line.
mut outputs := []string{}
mut names := os.ls(folder) or { []string{} }
names.sort()
for name in names {
	path := os.join_path(folder, name)
	if name in not_outputs || !os.is_file(path) {
		continue
	}
	outputs << os.read_file(path) or { '' }
}
haystack := outputs.join('\n').replace('\r\n', '\n')

code, diff, errors := run(git_exe, ['-C', root, 'diff', '-U0', '--no-color', '--no-ext-diff',
	'--src-prefix=a/', '--dst-prefix=b/', base_rev, '--', 'skills', md_rel, html_rel])
if code != 0 {
	fail('git diff ${base_rev} failed: ${errors.trim_space()}')
}

mut files := []string{}
mut hunks := map[string][]Hunk{}
mut file := ''
mut in_header := false
mut old_number := 0
mut new_number := 0
for line in diff.split('\n') {
	if line.starts_with('diff --git ') {
		in_header = true
		file = ''
	} else if in_header {
		if line.starts_with('+++ b/') {
			file = line[6..]
		} else if line.starts_with('@@ ') {
			in_header = false
		}
	}
	if in_header || !is_read(file) {
		continue
	}
	if line.starts_with('@@ ') {
		// `@@ -a,b +c,d @@`: the first removed line is line a of the base's file, the first added
		// line is line c of the working tree's.
		old_number = line.all_after('@@ -').all_before(' ').all_before(',').int() - 1
		new_number = line.all_after(' +').all_before(' ').all_before(',').int() - 1
		if file !in hunks {
			files << file
		}
		hunks[file] << Hunk{}
	} else if line.starts_with('-') {
		hunks[file][hunks[file].len - 1].old_lines << old_number
		hunks[file][hunks[file].len - 1].old_text << line[1..].trim_right('\r')
		old_number++
	} else if line.starts_with('+') {
		hunks[file][hunks[file].len - 1].new_lines << new_number
		hunks[file][hunks[file].len - 1].new_text << line[1..].trim_right('\r')
		new_number++
	}
}

// A hunk's removed lines stand where its added lines now stand; a token one of them already held
// is no new claim, which keeps a long line that was edited from counting all of its old tokens.
// In a skill a claim is read in its block, so it counts at the last added line it touches, and a
// claim of the base's file counts as removed when it touches a removed line of the hunk.
for f in files {
	skill := f.starts_with('skills/')
	mut new_claims := []Claim{}
	mut old_claims := []Claim{}
	if skill {
		text := (os.read_file(os.join_path(root, f)) or { '' }).replace('\r\n', '\n')
		new_claims = block_claims(text.split('\n'))
		c, old_text, _ := run(git_exe, ['-C', root, 'show', '${base_rev}:${f}'])
		if c == 0 {
			old_claims = block_claims(old_text.replace('\r\n', '\n').split('\n'))
		}
	}
	// In a skill each claim counts once, in the hunk of the last added line it touches.
	mut added := []int{}
	for h in hunks[f] {
		added << h.new_lines
	}
	mut counted := map[int][]string{}
	if skill {
		for c in new_claims {
			at := touched(c, added)
			if at >= 0 {
				counted[at] << c.token
			}
		}
	}
	for h in hunks[f] {
		mut removed := map[string]bool{}
		mut found := []string{}
		if skill {
			for c in old_claims {
				if touched(c, h.old_lines) >= 0 {
					removed[c.token] = true
				}
			}
			for l in h.new_lines {
				for token in counted[l] {
					found << '${l + 1}\t${token}'
				}
			}
		} else {
			for t in h.old_text {
				for token in line_tokens(f, t) {
					removed[token] = true
				}
			}
			for k, t in h.new_text {
				for token in line_tokens(f, t) {
					found << '${h.new_lines[k] + 1}\t${token}'
				}
			}
		}
		for entry in found {
			at := entry.all_before('\t')
			token := entry.all_after('\t')
			bare := if token.starts_with('`') { token[1..token.len - 1] } else { token }
			if token !in removed && bare !in allowed && !haystack.contains(bare) {
				problems << '${f}:${at}: no file of the outputs folder holds ${token}'
			}
		}
	}
}
if problems.len > 0 {
	println(problems.join('\n'))
	exit(1)
}
