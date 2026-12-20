// detect_cited_sections — lists every section of an RFC that a new or changed sentence
// names, one numbered line per section, with the sentence (vreview Angle I, comment ledger, rev 185).
// Each line is one ledger row: the row quotes the words of that section which say what the
// sentence says. `[one of N in its sentence]` marks a sentence that names several sections:
// each of them has to carry the whole sentence.
//
// Missed on vlang/v branch claude/quic-tls-server-handshake (adversarial round 2, 2026-12-19):
// "RFC 9001 §8.1 and RFC 7301 §3.2: the server's order decides" names two sections, and only
// the second says it. The ledger had one row for both; two blind passes missed it too, one with
// one row for both and one without a ledger.
//
// Read are whole-line comments (joined over their lines), prose, and each line of code by
// itself, with its trailing comment and its strings. A section is `§4.2`, `section 4.2`, `sec. 4.2`
// or `appendix A.1`. Its document is the RFC that `of` or `in` names behind it, else the last
// one named before it in the same block; a section of something else is listed with "no RFC
// named". An RFC named without a section is listed too.
//
// A sentence is new when the base copy has no sentence with the same words and the same
// citation, however its lines are broken. With no base copy every sentence is new.
//
// This is an enumerate-and-verify aid: a listed line is a row to fill, not a bug. A trailing
// comment is not joined with the comment lines below it.
//
// Usage: detect_cited_sections <file> [base_copy_or_empty]
// Exit: 1 = at least one citation listed; 0 = none; 2 = usage error.
module main

import os

// Unit is a text that is read as a whole: a block of comment lines, a paragraph or a line of
// code. `owner` holds the line index of each byte of `text`.
struct Unit {
mut:
	text  string
	owner []int
}

// Citation is one section, or one document named without a section (`section` is empty).
// `document` is empty when no RFC is named for the section.
struct Citation {
	at       int
	document string
	section  string
}

// Row is one citation with the sentence it stands in.
struct Row {
	line     int
	citation Citation
	sentence string
	together int // the sections in the sentence
}

// prose_of gives the text of a line that continues over line ends: a whole-line comment, or
// any line of a Markdown file. None for a line of code and for an empty one.
fn prose_of(line string, markdown bool, hash bool) ?string {
	trimmed := line.trim_space()
	mut text := trimmed
	if hash {
		if !trimmed.starts_with('#') {
			return none
		}
		text = trimmed.trim_left('#')
	} else if !markdown {
		if trimmed.starts_with('//') {
			text = trimmed.trim_left('/')
		} else if trimmed.starts_with('/*') {
			text = trimmed[2..]
		} else if trimmed.starts_with('* ') {
			text = trimmed[1..]
		} else {
			return none
		}
	}
	text = text.trim_string_right('*/').trim_space()
	if text == '' {
		return none
	}
	return text
}

// units_of splits a file into its units. Blank comment lines and blank lines end a unit.
fn units_of(lines []string, markdown bool, hash bool) []Unit {
	mut units := []Unit{}
	mut open := false
	for i, line in lines {
		prose := prose_of(line, markdown, hash) or {
			open = false
			units << Unit{line, []int{len: line.len, init: i}}
			continue
		}
		if !open {
			units << Unit{}
			open = true
		} else {
			units[units.len - 1].text += ' '
			units[units.len - 1].owner << i
		}
		units[units.len - 1].text += prose
		units[units.len - 1].owner << []int{len: prose.len, init: i}
	}
	return units
}

fn is_word_byte(c u8) bool {
	return c.is_letter() || c.is_digit() || c == `_`
}

// stands_at reports whether `part` stands at byte `at` of `text`. It compares in place: a slice
// of `text` is a copy of its rest, and one for each byte of a long text takes minutes.
fn stands_at(text string, at int, part string) bool {
	if at + part.len > text.len {
		return false
	}
	for i in 0 .. part.len {
		if text[at + i] != part[i] {
			return false
		}
	}
	return true
}

// word_at gives the position behind `word` (lower case) when it stands at `at` in `lower` and
// no letter, digit or `_` stands before it.
fn word_at(lower string, at int, word string) ?int {
	if !stands_at(lower, at, word) || (at > 0 && is_word_byte(lower[at - 1])) {
		return none
	}
	return at + word.len
}

// skip_any gives the first position from `from` on whose byte is not in `skipped`.
fn skip_any(text string, from int, skipped string) int {
	mut i := from
	for i < text.len && skipped.contains_u8(text[i]) {
		i++
	}
	return i
}

// number_at reads a section number at `from`: digits and dots, with one capital letter in front
// for an appendix. It gives the number and the position behind it.
fn number_at(text string, from int) ?(string, int) {
	mut i := from
	if i < text.len && text[i].is_capital() {
		i++
	}
	for i < text.len && (text[i].is_digit() || (text[i] == `.` && i > from)) {
		i++
	}
	if i < text.len && is_word_byte(text[i]) {
		return none
	}
	number := text[from..i].trim_right('.')
	if number == '' {
		return none
	}
	return number, from + number.len
}

// numbers_at reads the number at `from` and, for a `plural` keyword, the ones that follow it
// in a list or a range.
fn numbers_at(text string, from int, plural bool) ([]string, int) {
	mut numbers := []string{}
	mut end := from
	mut next := from
	for {
		number, behind := number_at(text, next) or { break }
		numbers << number
		end = behind
		if !plural {
			break
		}
		next = skip_any(text, end, ', -–')
		for word in ['and', 'or', 'to'] {
			after := next + word.len
			if stands_at(text, next, word) && (after == text.len || text[after] == ` `) {
				next = skip_any(text, after, ' ')
				break
			}
		}
	}
	return numbers, end
}

// rfc_at reads `RFC 9000`, `RFC9000` or `rfc-9000` at `at`.
fn rfc_at(lower string, at int) ?(string, int) {
	behind := word_at(lower, at, 'rfc') or { return none }
	from := skip_any(lower, behind, ' -')
	mut end := from
	for end < lower.len && lower[end].is_digit() {
		end++
	}
	if end == from || (end < lower.len && is_word_byte(lower[end])) {
		return none
	}
	return 'RFC ${lower[from..end]}', end
}

const section_words = ['sections', 'section', 'sec.', 'appendix']

// sections_at reads the sections named at `at`: `§4.2`, `§§4.1 and 4.2`, `section 4.2`. The list is
// empty when the sign or the word stands there without a number.
fn sections_at(text string, lower string, at int) ?([]string, int) {
	sign := '§'
	if stands_at(text, at, sign) {
		mut from := at
		mut signs := 0
		for stands_at(text, from, sign) {
			from += sign.len
			signs++
		}
		numbers, end := numbers_at(text, skip_any(text, from, ' '), signs > 1)
		return numbers, end
	}
	for word in section_words {
		behind := word_at(lower, at, word) or { continue }
		numbers, end := numbers_at(text, skip_any(text, behind, ' -'), word == 'sections')
		return numbers, end
	}
	return none
}

// document_behind gives the RFC of `of RFC 5246` or `in [RFC5246]` at `from`: an empty string
// when `of` names something else there, none when there is no `of` or `in` with an RFC.
fn document_behind(lower string, from int) ?string {
	of_stands := stands_at(lower, from, ' of ')
	if !of_stands && !stands_at(lower, from, ' in ') {
		return none
	}
	name, _ := rfc_at(lower, skip_any(lower, from + ' of '.len, '[')) or {
		if of_stands {
			return ''
		}
		return none
	}
	return name
}

// citations_of lists the sections and documents that `text` names, in order.
fn citations_of(text string) []Citation {
	lower := text.to_lower_ascii()
	mut out := []Citation{}
	mut document := ''
	mut i := 0
	for i < text.len {
		if name, end := rfc_at(lower, i) {
			document = name
			out << Citation{i, name, ''}
			i = end
			continue
		}
		if numbers, end := sections_at(text, lower, i) {
			named := document_behind(lower, end) or { document }
			for number in numbers {
				out << Citation{i, named, number}
			}
			i = end
			continue
		}
		i++
	}
	return out
}

// sentence_ends gives the positions behind each sentence of `text`. A full stop ends one when a
// space and neither a digit nor a small letter follow it.
fn sentence_ends(text string) []int {
	mut ends := []int{}
	for i in 0 .. text.len {
		if text[i] in [`.`, `!`, `?`] && i + 2 < text.len && text[i + 1] == ` `
			&& !text[i + 2].is_digit() && !(text[i + 2] >= `a` && text[i + 2] <= `z`) {
			ends << i + 1
		}
	}
	ends << text.len
	return ends
}

// rows_of lists the citations of a file. A document without a section is left out when the same
// sentence names a section of it.
fn rows_of(lines []string, markdown bool, hash bool) []Row {
	mut rows := []Row{}
	for unit in units_of(lines, markdown, hash) {
		citations := citations_of(unit.text)
		mut from := 0
		mut next := 0
		for end in sentence_ends(unit.text) {
			first := next
			for next < citations.len && citations[next].at < end {
				next++
			}
			inside := citations[first..next].clone()
			sections := inside.filter(it.section != '')
			for c in inside {
				if c.section == '' && sections.any(it.document == c.document) {
					continue
				}
				rows << Row{unit.owner[c.at], c, unit.text[from..end].trim_space(), sections.len}
			}
			from = end
		}
	}
	return rows
}

// key is what makes two rows the same citation in two versions of a file.
fn (r Row) key() string {
	return '${r.citation.document}|${r.citation.section}|${r.sentence}'
}

fn (r Row) str() string {
	c := r.citation
	name := if c.document == '' {
		'no RFC named, §${c.section}'
	} else if c.section == '' {
		'${c.document}, no section named'
	} else {
		'${c.document} §${c.section}'
	}
	mark := if c.section != '' && r.together > 1 {
		' [one of ${r.together} in its sentence]'
	} else {
		''
	}
	return 'line ${r.line + 1}: ${name}${mark} | ${r.sentence}'
}

fn main() {
	if os.args.len < 2 {
		eprintln('usage: detect_cited_sections <file> [base_copy_or_empty]')
		exit(2)
	}
	file := os.args[1]
	base := os.args[2] or { '' }
	println('=== cited section detector: ${file} ===')
	lines := os.read_lines(file) or {
		eprintln('cannot read ${file}')
		exit(2)
	}
	markdown := file.ends_with('.md')
	hash := ['.yml', '.yaml', '.sh'].any(file.ends_with(it))
	mut old := map[string]bool{}
	if base != '' {
		base_lines := os.read_lines(base) or {
			eprintln('cannot read ${base}')
			exit(2)
		}
		for row in rows_of(base_lines, markdown, hash) {
			old[row.key()] = true
		}
	}
	rows := rows_of(lines, markdown, hash).filter(it.key() !in old)
	if rows.len == 0 {
		println('RESULT: no new sentence names a section.')
		exit(0)
	}
	for i, row in rows {
		println('  [${i + 1}] ${row}')
	}
	println('RESULT: ${rows.len} citation(s) in new sentences; quote the words of each section.')
	exit(1)
}
