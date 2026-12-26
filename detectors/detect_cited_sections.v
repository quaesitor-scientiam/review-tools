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
// itself, with its strings (and, where no scanner cuts the comments out, its trailing comment). A section is `§4.2`, `section 4.2`, `sec. 4.2`
// or `appendix A.1`. Its document is the RFC that `of` or `in` names behind it, else the last
// one named before it in the same block; a section of something else is listed with "no RFC
// named". An RFC named without a section is listed too.
//
// A sentence is new when the base copy has no sentence with the same words and the same
// citation, however its lines are broken. With no base copy every sentence is new.
//
// This is an enumerate-and-verify aid: a listed line is a row to fill, not a bug. A trailing
// `//` comment is not joined with the comment lines below it.
//
// Usage: detect_cited_sections [--rfc <rfc_text_file>] [--prose] <file> [base_copy_or_empty]
// Exit: 1 = at least one citation listed; 0 = none; 2 = usage error.
// With `--rfc` (rev 203) the new sentences are checked against that RFC text, and exit 1 means a
// check flagged or something was not checked (a citation, a quote, text that was not read, or
// the comments of a file with no reader); see the `--rfc mode` block below.
module main

import os
import v.pref
import v.scanner
import v.token

// Unit is a text that is read as a whole: a block of comment lines, a paragraph or a line of
// code. `owner` holds the line index of each byte of `text`.
struct Unit {
mut:
	text    string
	owner   []int
	prose   bool // a comment (a block, or a trailing one) or a paragraph, not a line of code
	scanned bool // a line of code whose comments were cut out by `scanned_units`
}

// Citation is one section, or one document named without a section (`section` is empty).
// `document` is empty when no RFC is named for the section.
struct Citation {
	at       int
	end      int // the byte behind the list of section numbers, or behind the RFC name
	document string
	section  string
	spot     int // the byte where the section number, or the number of the RFC, starts
}

// Row is one citation with the sentence it stands in.
struct Row {
	line     int
	citation Citation
	sentence string
	together int // the sections in the sentence
	unit     int // the index of its unit
	from     int // the sentence, as bytes of the unit
	end      int
	before   string // the sentence up to the citation
	after    string // the sentence behind the citation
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
			units << Unit{
				text:  line
				owner: []int{len: line.len, init: i}
			}
			continue
		}
		if !open {
			units << Unit{
				prose: true
			}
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
// in a list or a range. It gives the numbers, the byte where each stands and the end of the last.
fn numbers_at(text string, from int, plural bool) ([]string, []int, int) {
	mut numbers := []string{}
	mut spots := []int{}
	mut end := from
	mut next := from
	for {
		number, behind := number_at(text, next) or { break }
		numbers << number
		spots << next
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
	return numbers, spots, end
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
// empty when the sign or the word stands there without a number. The byte of each number is given
// with it (rev 203).
fn sections_at(text string, lower string, at int) ?([]string, []int, int) {
	sign := '§'
	if stands_at(text, at, sign) {
		mut from := at
		mut signs := 0
		for stands_at(text, from, sign) {
			from += sign.len
			signs++
		}
		numbers, spots, end := numbers_at(text, skip_any(text, from, ' '), signs > 1)
		return numbers, spots, end
	}
	for word in section_words {
		behind := word_at(lower, at, word) or { continue }
		numbers, spots, end := numbers_at(text, skip_any(text, behind, ' -'), word == 'sections')
		return numbers, spots, end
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
			out << Citation{
				at:       i
				end:      end
				document: name
				spot:     skip_any(lower, i + 3, ' -')
			}
			i = end
			continue
		}
		if numbers, spots, end := sections_at(text, lower, i) {
			named := document_behind(lower, end) or { document }
			for k, number in numbers {
				out << Citation{
					at:       i
					end:      end
					document: named
					section:  number
					spot:     spots[k]
				}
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
fn rows_of(units []Unit) []Row {
	mut rows := []Row{}
	for k, unit in units {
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
				rows << Row{
					line:     unit.owner[c.at]
					citation: c
					sentence: unit.text[from..end].trim_space()
					together: sections.len
					unit:     k
					from:     from
					end:      end
					before:   unit.text[from..c.at]
					after:    unit.text[if c.end < end { c.end } else { end }..end]
				}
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

// name says which section of which document a citation names, or that it names one of them only.
fn (c Citation) name() string {
	if c.document == '' {
		return 'no RFC named, §${c.section}'
	}
	if c.section == '' {
		return '${c.document}, no section named'
	}
	return '${c.document} §${c.section}'
}

fn (r Row) str() string {
	c := r.citation
	mark := if c.section != '' && r.together > 1 {
		' [one of ${r.together} in its sentence]'
	} else {
		''
	}
	return 'line ${r.line + 1}: ${c.name()}${mark} | ${r.sentence}'
}

// Span is the bytes of one comment in a file whose lines are joined with `\n`.
struct Span {
	start int
	end   int
}

// v_comments gives the comments of V source as V's own scanner reads them.
fn v_comments(src string) []Span {
	prefs := &pref.Preferences{}
	mut s := scanner.new_scanner(prefs, .scan_comments)
	mut files := token.FileSet.new()
	s.init(files.add_file('checked.v', src.len), src)
	mut spans := []Span{}
	for {
		t := s.scan()
		if t == .eof {
			break
		}
		if t == .comment {
			spans << Span{s.pos, s.offset}
		}
	}
	return spans
}

// is_digit_separator reports whether the `'` at `at` of C source stands inside a number, as in
// `1'000`: the word it is part of starts with a digit. `u8'a'` starts with a
// letter, so its `'` opens a literal.
fn is_digit_separator(src string, at int) bool {
	mut from := at
	for from > 0 && (is_word_byte(src[from - 1]) || src[from - 1] == `'`) {
		from--
	}
	return src[from].is_digit()
}

// c_comments gives the comments of C source. A quote mark opens a literal that ends at the same
// mark, or at a line end that no `\` escapes.
fn c_comments(src string) []Span {
	mut spans := []Span{}
	mut quote := u8(0)
	mut i := 0
	for i < src.len {
		c := src[i]
		if quote != 0 {
			if c == `\\` {
				i += 2
				continue
			}
			if c == quote || c == `\n` {
				quote = 0
			}
		} else if c == `'` && is_digit_separator(src, i) {
			// Nothing opens.
		} else if c == `"` || c == `'` {
			quote = c
		} else if stands_at(src, i, '//') {
			end := src.index_after('\n', i) or { src.len }
			spans << Span{i, end}
			i = end
			continue
		} else if stands_at(src, i, '/*') {
			mut end := src.len
			if at := src.index_after('*/', i + 2) {
				end = at + 2
			}
			spans << Span{i, end}
			i = end
			continue
		}
		i++
	}
	return spans
}

// comment_text takes the comment marks off the part of a comment that stands on one line.
fn comment_text(part string) string {
	mut text := part.trim_space()
	if text.starts_with('//') {
		text = text.trim_left('/')
	} else if text.starts_with('/*') {
		text = text[2..]
	} else if text == '*' || text.starts_with('* ') {
		text = text[1..]
	}
	return text.trim_string_right('*/').trim_space()
}

// scanned_units splits source into its units by its comments: whole-line comments are joined,
// the first line of a trailing comment stands alone (the later lines of a trailing `/* */` are
// read as whole-line comments), and the code of a line is a unit of its own.
fn scanned_units(lines []string, spans []Span) []Unit {
	mut units := []Unit{}
	mut open := false
	mut start := 0
	mut k := 0
	for i, line in lines {
		end := start + line.len
		mut code := line.bytes()
		mut parts := []string{}
		for k < spans.len && spans[k].end <= start {
			k++
		}
		for n := k; n < spans.len && spans[n].start < end; n++ {
			from := if spans[n].start > start { spans[n].start - start } else { 0 }
			to := if spans[n].end < end { spans[n].end - start } else { line.len }
			for b in from .. to {
				code[b] = ` `
			}
			parts << comment_text(line[from..to])
		}
		start = end + 1
		rest := code.bytestr()
		whole := rest.trim_space() == ''
		if !whole {
			units << Unit{
				text:    rest
				owner:   []int{len: rest.len, init: i}
				scanned: true
			}
		}
		text := parts.filter(it != '').join(' ')
		if text == '' {
			open = false
			continue
		}
		if !whole || !open {
			units << Unit{
				prose: true
			}
		} else {
			units[units.len - 1].text += ' '
			units[units.len - 1].owner << i
		}
		units[units.len - 1].text += text
		units[units.len - 1].owner << []int{len: text.len, init: i}
		open = whole
	}
	return units
}

// The files that `--rfc` has a comment reader for.
const v_suffixes = ['.v', '.vsh']
const c_suffixes = ['.c', '.h']

// unread_file gives the verdict for a file that `--rfc` has no comment reader for, or none for one
// it reads: V, C and text. Which lines of another file are comments is a guess, so a quote can be
// taken for code and left out; the row keeps such a run from exiting 0.
fn unread_file(file string, markdown bool) ?Verdict {
	if markdown || v_suffixes.any(file.ends_with(it)) || c_suffixes.any(file.ends_with(it)) {
		return none
	}
	suffix := os.file_ext(file)
	kind := if suffix == '' { 'files with no extension' } else { '${suffix} files' }
	return Verdict{
		text: 'the comments of this file'
		note: 'not checked: no comment reader for ${kind}'
	}
}

// checked_units gives the units `--rfc` reads: by the comments of V and C source, else as
// `units_of` splits them.
fn checked_units(lines []string, file string, markdown bool, hash bool) []Unit {
	if !markdown && v_suffixes.any(file.ends_with(it)) {
		return scanned_units(lines, v_comments(lines.join('\n')))
	}
	if !markdown && c_suffixes.any(file.ends_with(it)) {
		return scanned_units(lines, c_comments(lines.join('\n')))
	}
	return units_of(lines, markdown, hash)
}

// Unread is something in a text that looks like an RFC number, a section number or a quote mark
// and that the reader did not take. `scope` is what else has to stay for a base copy to hold it:
// the RFC carried to a number, the whole unit of a quote mark.
struct Unread {
	line     int
	what     string
	sentence string
	scope    string
}

fn (u Unread) key() string {
	return 'u|${u.what}|${u.sentence}|${u.scope}'
}

// The `Quotation_Mark` characters of Unicode 18.0.0 (PropList.txt), without U+0022, which the
// quote check reads, and without the apostrophes U+0027, U+2019 and U+FF07: a text quoted with
// those alone is not listed.
const other_quote_marks = ['«', '»', '‘', '‚', '‛', '“', '”', '„', '‟', '‹',
	'›', '⹂', '「', '」', '『', '』', '〝', '〞', '〟', '﹁', '﹂', '﹃', '﹄',
	'＂', '｢', '｣']

// number_spot reads a number at `at` that starts a word: digits with dots, or a capital letter
// followed by a dot and digits. It gives the position behind it.
fn number_spot(text string, at int) ?int {
	if at >= text.len || (at > 0 && is_word_byte(text[at - 1])) {
		return none
	}
	mut i := at
	lettered := text[i].is_capital() && i + 2 < text.len && text[i + 1] == `.`
		&& text[i + 2].is_digit()
	if lettered {
		i += 2
	}
	if !text[i].is_digit() {
		return none
	}
	for i < text.len && (text[i].is_digit()
		|| (text[i] == `.` && i + 1 < text.len && text[i + 1].is_digit())) {
		i++
	}
	// A part of three digits or more behind a letter makes it a name (`X.509`), not a section.
	if lettered && text[at + 2..i].split('.').any(it.len >= 3) {
		return none
	}
	return i
}

const section_separators = ' ,/&-–—§'

const section_joiners = ['and', 'or', 'to', 'through', 'sections', 'section']

// rfc_like reports whether the number at `at` has three digits or more and no dot.
fn rfc_like(text string, at int) bool {
	end := number_spot(text, at) or { return false }
	return end - at >= 3 && !text[at..end].contains('.')
}

// protocol_names are the names a version number stands behind. In a sentence that cites a
// section, a number behind another name is listed, unless `ends_a_word` takes it.
const protocol_names = ['TLS', 'DTLS', 'SSL', 'HTTP']

// version_major gives the digit before the dot when the number at `at` has the shape of a version:
// 1 to 3, one dot, one digit.
fn version_major(text string, at int) ?u8 {
	rest := text[at..]
	if rest.len < 3 || rest[0] !in [`1`, `2`, `3`] || rest[1] != `.` || !rest[2].is_digit() {
		return none
	}
	if rest.len > 3
		&& (rest[3].is_digit() || (rest[3] == `.` && rest.len > 4 && rest[4].is_digit())) {
		return none
	}
	return rest[0]
}

// is_version reports whether the number at `at` is a version of a protocol: it has the shape of
// one and stands behind one of protocol_names (`TLS 1.3`, `HTTP/1.1`), or behind a version with
// the same major number, with a space, `and`, `or`, `,` or `/` between.
fn is_version(text string, at int) bool {
	major := version_major(text, at) or { return false }
	mut i := at
	for i > 0 && text[i - 1] in [` `, `-`, `/`] {
		i--
	}
	mut from := i
	for from > 0 && is_word_byte(text[from - 1]) {
		from--
	}
	if text[from..i] in protocol_names {
		return true
	}
	mut end := text[..at].trim_right(' ,/').len
	for word in [' and', ' or'] {
		if text[..end].ends_with(word) {
			end = text[..end - word.len].trim_right(' ,').len
		}
	}
	mut before := end
	for before > 0 && (text[before - 1].is_digit() || text[before - 1] == `.`) {
		before--
	}
	if before == end {
		return false
	}
	other := version_major(text, before) or { return false }
	return other == major && is_version(text, before)
}

// lone_letter gives the position behind the letter of an appendix at `at`: one capital that no
// letter, digit or `_` stands beside.
fn lone_letter(text string, at int) ?int {
	if at >= text.len || !text[at].is_capital() || (at > 0 && is_word_byte(text[at - 1]))
		|| (at + 1 < text.len && is_word_byte(text[at + 1])) {
		return none
	}
	return at + 1
}

// listed_spots gives where the numbers start that follow a section word or `RFC` from `from`: the
// first one, and each one that one of `separators` or `joiners` joins. With `letters` a lone
// capital counts as a number, as an appendix is named.
fn listed_spots(text string, lower string, from int, separators string, joiners []string, letters bool) []int {
	mut spots := []int{}
	mut i := skip_any(text, from, ' -§')
	for {
		mut end := 0
		if behind := number_spot(text, i) {
			end = behind
		} else if letters {
			end = lone_letter(text, i) or { break }
		} else {
			break
		}
		spots << i
		mut next := end
		for {
			before := next
			next = skip_any(text, next, separators)
			for word in joiners {
				if _ := word_at(lower, next, word) {
					next += word.len
					break
				}
			}
			if next == before {
				break
			}
		}
		if next == end {
			break
		}
		i = next
	}
	return spots
}

// sentence_of gives where the sentence that holds byte `at` of `text` starts and ends.
fn sentence_of(text string, at int) (int, int) {
	mut first := 0
	for end in sentence_ends(text) {
		if end > at {
			return first, end
		}
		first = end
	}
	return first, text.len
}

// unread_numbers adds the section and RFC numbers of a unit that no citation took: those listed
// behind a section word or `RFC`, and in a sentence that cites a section every number with a
// dot that no `.` precedes and that is not a protocol version.
fn unread_numbers(text string, cites []Citation, mut found map[int]string) {
	lower := text.to_lower_ascii()
	taken := cites.map(it.spot)
	for i in 0 .. text.len {
		mut spots := []int{}
		mut kind := 'section number'
		if stands_at(text, i, '§') {
			spots = listed_spots(text, lower, i + '§'.len, section_separators, section_joiners, false)
		} else if behind := word_at(lower, i, 'rfc') {
			kind = 'RFC number'
			plural := if stands_at(lower, behind, 's') { 1 } else { 0 }
			// Only a whole number of three digits or more is taken for another RFC here.
			spots = listed_spots(text, lower, behind + plural, ' ,/&', ['and', 'or'], false).filter(rfc_like(text, it))
		} else {
			for word in ['sections', 'section', 'sec.', 'appendices', 'appendix'] {
				behind := word_at(lower, i, word) or { continue }
				spots = listed_spots(text, lower, behind, section_separators, section_joiners,
					word.starts_with('append'))
				break
			}
		}
		if behind := number_spot(text, i) {
			first, last := sentence_of(text, i)
			sectioned := cites.any(it.section != '' && it.at >= first && it.at < last)
			if sectioned && text[i..behind].contains('.') && (i == 0 || text[i - 1] != `.`)
				&& !is_version(text, i) {
				spots << i
			}
		}
		for spot in spots {
			if spot !in taken && spot !in found {
				behind := number_spot(text, spot) or { lone_letter(text, spot) or { continue } }
				found[spot] = '${kind} ${text[spot..behind]}'
			}
		}
	}
}

// unread_marks lists the sentences of a unit that hold a quote mark the quote check does not
// read: any of `other_quote_marks`, with or without a partner and however few the words, and in
// code the last `"` of an odd number. A line of code that cites no section is left out. The marks
// are found as bytes, so text that is no valid UTF-8 is read like any other.
fn unread_marks(unit Unit, cites []Citation) []Unread {
	text := unit.text
	if !unit.prose && !cites.any(it.section != '') {
		return []
	}
	mut dangling := -1
	if !unit.prose && text.count('"') % 2 == 1 {
		dangling = text.last_index('"') or { -1 }
	}
	mut out := []Unread{}
	mut from := 0
	for end in sentence_ends(text) {
		for i in from .. end {
			mut what := 'a quote mark without a partner'
			if i != dangling {
				if text[i] < 0x80 || !other_quote_marks.any(stands_at(text, i, it)) {
					continue
				}
				what = 'a quote mark other than "'
			}
			out << Unread{unit.owner[i], what, text[from..end].trim_space(), text}
			break
		}
		from = end
	}
	return out
}

// document_at gives the RFC that the block has named last before byte `at`.
fn document_at(cites []Citation, at int) string {
	mut document := ''
	for c in cites {
		if c.at < at && c.document != '' {
			document = c.document
		}
	}
	return document
}

// ends_a_word reports whether a number like a version at `at` of the unit closes a word of small
// letters and a hyphen, as `1.3` does in `pre-1.3`, or in `pre-` with `1.3` on the next line.
// `TLS-7.1`, `Ab-2.0` and `appendices-3.1` stay listed.
fn ends_a_word(unit Unit, at int) bool {
	_ := version_major(unit.text, at) or { return false }
	mut end := at
	if end >= 2 && unit.text[end - 1] == ` ` && unit.owner[end - 2] != unit.owner[at] {
		end--
	}
	if end < 2 || unit.text[end - 1] != `-` {
		return false
	}
	mut from := end - 1
	for from > 0 && unit.text[from - 1].is_letter() {
		from--
	}
	word := unit.text[from..end - 1]
	return word != '' && word == word.to_lower_ascii() && word != 'appendices'
}

// unread_of lists the numbers and quote marks that no reader takes, leaving out versions,
// `pre-1.3` and short RFC numbers.
fn unread_of(units []Unit) []Unread {
	mut out := []Unread{}
	for unit in units {
		cites := citations_of(unit.text)
		mut found := map[int]string{}
		unread_numbers(unit.text, cites, mut found)
		for spot, what in found {
			if ends_a_word(unit, spot) {
				continue
			}
			first, last := sentence_of(unit.text, spot)
			out << Unread{unit.owner[spot], what, unit.text[first..last].trim_space(), document_at(cites,
				spot)}
		}
		out << unread_marks(unit, cites)
	}
	return out
}

// ---- --rfc mode (rev 203) --------------------------------------------------------------------
// With `--rfc <file>` each NEW sentence is checked against the text of one RFC:
//  1. a section of that RFC that it cites has a heading in the file;
//  2. a quoted string of four or more words is in the file (whitespace collapsed, a hyphen
//     between two letters that white space follows joined to the next word), and inside a section
//     of that RFC that its sentence cites. A quote one cited section has and another has not, or
//     one found in the file while a cited section has no heading, is not checked; one that no
//     cited section has is flagged;
//  3. the words of five or more letters, without the common words of `claim_stop_words`, of each
//     clause of the cite's sentence that has a claim verb (`claim_verbs`), occur in the text of the
//     cited section.
// A citation or a quote that no check reached gets a line that says `not checked:` and why, the
// RESULT line counts them, and the exit is 1. Those include a cite of another RFC, a cite that
// names no RFC, an RFC named with no section, a cite with no such clause and no checked quote, a
// quote in a sentence that cites another RFC, a quote a cited section lacks or has no heading
// for, a quote in a string of a line of code whose code cites a section, a quote under four words
// in a sentence that cites a section, a comment block with an odd number of double quote marks
// (the pairs cannot be told), text that was not read and a file with no reader.
// A second look (`unread_of`) does not trust the reader. It lists as `not checked: not read:`
// what reads as a number behind a section word, or as an RFC number of three digits or more
// behind `RFC`, and a number with a dot in a sentence that cites a section (but not a protocol
// version, `is_version`, or one that ends a hyphenated word, `ends_a_word`), when no citation
// took it, and every sentence with a quote mark other than `"`, however few its words (in a line
// of code only when the code itself cites a section: in `.v` and `.c` files the trailing comment
// is read apart and does not count). Left out on purpose, so not listed: a clause with no claim
// verb; a quote in `"` under four words in a sentence that cites no section; text in apostrophes
// or backticks, U+2019 included; a quote in code whose sentence names neither a section nor an
// RFC, which in a `.sh` or `.yml` file takes in a trailing `#` comment. In a `.c` or `.h` file a
// `//` comment that a `\` carries to the next line is not followed, so that line is read as code.
// A file that is none of V, C and text (`.md`, or `--prose`) gets one line `not checked: no comment
// reader for ...`, so its run never exits 0: which of its lines are comments is a guess.
// In `.v` and `.vsh` files the comments are found by V's scanner, and in `.c` and `.h` files by
// `c_comments`. A section ends at the next heading of its depth or above, or at an unnumbered
// heading in column 0 (`Acknowledgements`, `Author's Address`). `--prose` reads the file as text that
// wraps over lines (a commit message, a PR body), as a `.md` file is. Check 3 finds a missing word,
// not a true claim: a word that is there says only that the claim may be in the section. Common
// verbs of citing (`lists`, `holds`, `gives`) are in `claim_stop_words`; another verb the section
// does not use is a false flag to read. A quote that crosses a page break is read without the
// footer and header lines of the page (`is_page_furniture`). With a base copy, a citation or a quote is left
// out when the base copy has it in the same sentence. The rows of a Markdown table are read
// joined unless a sentence end splits them, so an added row lists the rows joined to it again.
// Missed on vlang/v branch claude/quic-server-hello-alerts (adversarial round 2, 2026-12-23): a
// test comment said "RFC 9846 section 6.2 gives each alert a number"; section 6.2 has the
// descriptions and the numbers are in the enum of section 6.

const claim_stop_words = ['section', 'sections', 'which', 'their', 'these', 'those', 'there', 'where',
	'would', 'should', 'could', 'about', 'after', 'before', 'other', 'every', 'gives', 'giving',
	'given', 'states', 'stated', 'says', 'requires', 'defines', 'allows', 'means', 'makes', 'under',
	'while', 'being', 'shall', 'tells', 'named', 'names', 'again', 'lists', 'listed', 'holds',
	'describes', 'specifies', 'contains', 'covers', 'shows', 'mentions', 'using']

// Heading is one heading of an RFC text: numbered (`6.2.  Error Alerts`, `Appendix A.  Title`),
// or unnumbered (`number` empty, `depth` 0).
struct Heading {
	number string
	depth  int
	line   int
}

// Rfc is the text of one RFC: its name (`RFC 9846`), its lines without page furniture, and its headings.
struct Rfc {
	name     string
	lines    []string
	headings []Heading
}

// heading_of reads a numbered heading. Only a line that starts in column 0 is one; the table of
// contents and the text of the body are indented (figures may not be).
fn heading_of(line string, at int) ?Heading {
	if line == '' || line[0] == ` ` || line[0] == `\t` {
		return none
	}
	mut rest := line
	if rest.starts_with('Appendix ') {
		rest = rest['Appendix '.len..]
		if rest == '' {
			return none
		}
	}
	mut i := 0
	if rest[0].is_capital() && rest.len > 1 && rest[1] == `.` {
		i = 1
	} else if !rest[0].is_digit() {
		return none
	}
	for i < rest.len && (rest[i].is_digit() || rest[i] == `.`) {
		i++
	}
	if i >= rest.len || rest[i] != ` ` {
		return none
	}
	number := rest[..i].trim_right('.')
	if number == '' {
		return none
	}
	return Heading{number, number.split('.').len, at}
}

// rfc_name_of reads the number from the `Request for Comments: 9846` line near the top.
fn rfc_name_of(lines []string) string {
	top := if lines.len < 40 { lines.len } else { 40 }
	for line in lines[..top] {
		if line.starts_with('Request for Comments:') {
			digits := line['Request for Comments:'.len..].fields()[0] or { '' }
			return if digits == '' { '' } else { 'RFC ${digits}' }
		}
	}
	return ''
}

// is_page_furniture tells the footer and the header that an RFC text carries at each page break
// (`Eastlake  Standards Track  [Page 6]`, `RFC 6066  TLS Extension Definitions  January 2011`). They stand inside a quoted sentence that crosses a page, so
// they are left out.
fn is_page_furniture(line string) bool {
	// A header may start with the form feed that ends the page before it.
	bare := line.trim_left('\f')
	trimmed := bare.trim_space()
	if trimmed.ends_with(']') && trimmed.contains('[Page ') {
		return true
	}
	return bare.starts_with('RFC ') && bare.len > 40 && bare[bare.len - 1].is_digit()
		&& bare[bare.len - 5].is_space()
}

// unnumbered_heading_of reads a heading with no number (`Acknowledgements`, `Author's Address`): a
// line in column 0 that starts with a capital letter and holds letters, apostrophes and hyphens in
// words set apart by one space. It has depth 0, so it ends the section above it.
fn unnumbered_heading_of(line string, at int) ?Heading {
	if line.len < 3 || !line[0].is_capital() {
		return none
	}
	for i in 0 .. line.len {
		c := line[i]
		if c.is_letter() || c == `'` || c == `-` {
			continue
		}
		if c == ` ` && i + 1 < line.len && line[i + 1] != ` ` {
			continue
		}
		return none
	}
	return Heading{'', 0, at}
}

fn load_rfc(path string) ?Rfc {
	all := os.read_lines(path) or { return none }
	lines := all.filter(!is_page_furniture(it))
	mut headings := []Heading{}
	for i, line in lines {
		if h := heading_of(line, i) {
			headings << h
		} else if u := unnumbered_heading_of(line, i) {
			headings << u
		}
	}
	return Rfc{rfc_name_of(lines), lines, headings}
}

// joined_lines gives the lines of an RFC as one text. A line that ends in a letter and a hyphen
// is put against a digit that starts the next one (`pre-` and `1.3` read `pre-1.3`). Inside a line
// `level- 1` stays two words.
fn joined_lines(lines []string) string {
	mut out := []u8{}
	for line in lines {
		next := line.trim_space()
		glued := out.len > 1 && out.last() == `-` && out[out.len - 2].is_letter() && next != ''
			&& next[0].is_digit()
		if !glued {
			out << ` `
		}
		out << next.bytes()
	}
	return out.bytestr()
}

// normalize collapses every run of white space to one space and joins a hyphen between two
// letters that white space follows to the next word (`pre-` and `shared` read `pre-shared`): an
// RFC text breaks lines at hyphens.
fn normalize(text string) string {
	words := text.fields().join(' ')
	mut out := []u8{cap: words.len}
	for i in 0 .. words.len {
		if words[i] == ` ` && i >= 2 && i + 1 < words.len && words[i - 1] == `-`
			&& words[i - 2].is_letter() && words[i + 1].is_letter() {
			continue
		}
		out << words[i]
	}
	return out.bytestr()
}

// section_text gives the lines of a section with its subsections, or none for a number the file
// has no heading for.
fn (r Rfc) section_text(number string) ?string {
	for k, h in r.headings {
		if h.number != number {
			continue
		}
		mut stop := r.lines.len
		for next in r.headings[k + 1..] {
			if next.depth <= h.depth {
				stop = next.line
				break
			}
		}
		return normalize(joined_lines(r.lines[h.line..stop]))
	}
	return none
}

const claim_verbs = ['lists', 'says', 'defines', 'gives', 'names', 'requires', 'means', 'is', 'are']

// has_claim_verb reports whether a word of the clause is one of `claim_verbs`.
fn has_claim_verb(clause string) bool {
	mut word := []u8{}
	for c in (clause + ' ').bytes() {
		if c.is_letter() {
			word << (c | 0x20)
			continue
		}
		if word.len > 0 && word.bytestr() in claim_verbs {
			return true
		}
		word.clear()
	}
	return false
}

// claim_words gives the words of five or more letters, leaving out `claim_stop_words`, of every
// clause of the sentence that holds a claim verb (`claim_verbs`). The sentence is `before` and
// `after` with the cite between them, without the text inside double quotes (the quote check reads
// that), cut into clauses at `;`, `,`, `:`, `(`, `)`, the cite and the words `and`, `but` and `or`. A clause without a claim verb is not read. None means
// that no clause has a verb and a word, and the caller then relies
// on the sentence's checked quotes, or says so. The verb list was chosen by hand, not from a
// system list.
fn claim_words(before string, after string) []string {
	mut sentence := ''
	for i, part in (before + ' | ' + after).split('"') {
		if i % 2 == 0 {
			sentence += part + ' | '
		}
	}
	for stop in [';', ',', '(', ')', ':'] {
		sentence = sentence.replace(stop, ' | ')
	}
	for stop in [' and ', ' but ', ' or '] {
		sentence = sentence.replace(stop, ' | ')
	}
	mut words := []string{}
	for clause in sentence.split('|') {
		if !has_claim_verb(clause) {
			continue
		}
		for word in words_of(clause) {
			if word !in words {
				words << word
			}
		}
	}
	return words
}

fn words_of(clause string) []string {
	mut words := []string{}
	mut word := []u8{}
	for c in (clause + ' ').bytes() {
		if c.is_letter() {
			word << (c | 0x20)
			continue
		}
		if word.len >= 5 {
			text := word.bytestr()
			if text !in claim_stop_words && text !in words {
				words << text
			}
		}
		word.clear()
	}
	return words
}

// in_text reports whether the lower-case word stands in the lower-case text as a whole word: a
// letter on neither side. `nature` is not in `signatures`, and `alert` is not in `alerts`.
fn in_text(lower_text string, word string) bool {
	mut from := 0
	for {
		at := lower_text.index_after(word, from) or { return false }
		end := at + word.len
		if (at == 0 || !lower_text[at - 1].is_letter()) && (end == lower_text.len || !lower_text[end].is_letter()) {
			return true
		}
		from = at + 1
	}
	return false
}

// Verdict is the result of one check. `flag` is empty when the check found nothing; `note` says
// why a citation or a quote was not checked at all; `ok` replaces the usual words of an ok line.
struct Verdict {
	line int
	text string
	flag string
	note string
	ok   string
}

// check_row checks one cited section of the RFC. The caller has seen that the row names it. A cite
// with no heading in the file is a flag; one with no claim word beside it is covered by the quotes
// of its sentence that are checked (`quotes`), each of which its section has to hold, else it is not
// checked.
fn check_row(r Rfc, row Row, quotes []string) Verdict {
	c := row.citation
	label := '${c.document} §${c.section}'
	text := r.section_text(c.section) or {
		return Verdict{
			line: row.line
			text: label
			flag: 'no heading ${c.section} in the file'
		}
	}
	lower := text.to_lower_ascii()
	words := claim_words(row.before, row.after)
	if words.len == 0 {
		// A cite that only says where a quote stands is covered by the check of that quote.
		if quotes.len > 0 {
			if !quotes.all(text.contains(it)) {
				return Verdict{
					line: row.line
					text: label
					note: 'not checked: the quote is not in this section'
				}
			}
			return Verdict{
				line: row.line
				text: label
				ok:   'ok (heading found; the quote in the sentence is checked)'
			}
		}
		return Verdict{
			line: row.line
			text: label
			note: 'not checked: no claim verb with a word of five letters beside the cite'
		}
	}
	mut missing := []string{}
	for word in words {
		if !in_text(lower, word) {
			missing << word
		}
	}
	if missing.len > 0 {
		return Verdict{
			line: row.line
			text: label
			flag: 'the section has not the word(s) ${missing.join(', ')} of the claim; read it'
		}
	}
	return Verdict{
		line: row.line
		text: label
	}
}

// QuoteItem is one string in double quotes, found in a comment, a paragraph or a line of code: four
// or more words, or fewer beside a section cite. `window` holds the sentences it stands in (more than one when the quote crosses a full
// stop) and `cites` the citations of those sentences, with the document of the whole block
// carried to them as `citations_of` does. `open` and `close` are the bytes of its two marks in
// the unit.
//
// `skip` is set when the item's own text gives the reason it is not checked, the text after
// `not checked: `; `check_quote` rejects a quote beside another RFC later. A comment block with an
// odd number of quote marks gets one such item with no quote.
struct QuoteItem {
	line   int
	quote  string
	window string
	cites  []Citation
	skip   string
	open   int
	close  int
}

// key is what makes two quotes the same in two versions of a file.
fn (q QuoteItem) key() string {
	cited := q.cites.map('${it.document} ${it.section}').join(',')
	return 'q|${q.quote}|${q.window}|${cited}'
}

// covers reports whether this quote is checked against the RFC `r` and stands in the sentence of
// `row`: then a cite in that sentence that has no claim words only says where the quote stands, and
// the check of the quote is its check. A quote that is skipped, or that stands in a sentence which
// cites another RFC, covers nothing. The caller gives the quotes of the unit of the row only, and
// the marks of the quote have to reach into the bytes of the sentence.
fn (q QuoteItem) covers(r Rfc, row Row) bool {
	if q.skip != '' || q.cites.any(it.document != '' && it.document != r.name) {
		return false
	}
	return q.open < row.end && q.close >= row.from
}

const literal_skip = 'the quote is a string literal of a line of code'
const odd_skip = 'odd number of double quote marks in the comment block'

const short_skip = 'under four words'

// comment_start gives the byte where the trailing comment of a line of code starts: the first `//`
// that stands outside a double-quoted string, or the length of the line when it has none. A
// backslash in a string escapes the character behind it.
fn comment_start(text string) int {
	mut in_string := false
	mut i := 0
	for i < text.len {
		c := text[i]
		if in_string && c == `\\` {
			i += 2
			continue
		}
		if c == `"` {
			in_string = !in_string
		} else if !in_string && c == `/` && i + 1 < text.len && text[i + 1] == `/` {
			return i
		}
		i++
	}
	return text.len
}

// quote_items_of gives the quotes of one unit to check. A block of comment lines is read as a
// whole; a line of code is read in two parts, its trailing comment (after the first `//` that
// stands outside a string) like a block of comment lines, and the code before it, whose strings
// are items with `skip` set when the sentence they stand in names a section or an RFC.
fn quote_items_of(unit Unit) []QuoteItem {
	if unit.scanned && !unit.prose {
		return paired_quotes(unit.text, unit.owner, literal_skip, 0)
	}
	if unit.prose {
		return paired_quotes(unit.text, unit.owner, '', 0)
	}
	cut := comment_start(unit.text)
	mut out := paired_quotes(unit.text[..cut], unit.owner[..cut], literal_skip, 0)
	if cut < unit.text.len {
		out << paired_quotes(unit.text[cut + 2..], unit.owner[cut + 2..], '', cut + 2)
	}
	return out
}

// unwrapped gives `text[from..to]`, where `owner` holds the line of each byte, without the spaces
// a line break left between `pre-` and `1.3`, as `joined_lines` reads an RFC.
fn unwrapped(text string, owner []int, from int, to int) string {
	mut out := []u8{cap: to - from}
	mut i := from
	for i < to {
		out << text[i]
		// The closing quote mark at `to` is neither a space nor a digit.
		if text[i] == `-` && text[i - 1].is_letter() && text[i + 1] == ` ` && text[i + 2].is_digit()
			&& owner[i + 2] != owner[i] {
			i++
		}
		i++
	}
	return out.bytestr()
}

// paired_quotes pairs the double quotes of `text` in order and gives each pair of four or more
// words, and each shorter one in a sentence that cites a section, to be reported as not checked.
// With `literal` empty the text is a comment: an odd number of quote marks makes the pairs
// unknowable, so one item with `skip` set stands for the whole text and no quote is read. With
// `literal` set the text is code: four or more words count when the sentence names a section or
// an RFC, fewer when it cites a section, and the item carries `literal` as its `skip`. `offset` is where `text` starts in its unit.
fn paired_quotes(text string, owner []int, literal string, offset int) []QuoteItem {
	ends := sentence_ends(text)
	cites := citations_of(text)
	mut out := []QuoteItem{}
	if literal == '' && text.count('"') % 2 == 1 {
		return [
			QuoteItem{
				line:   owner[text.index('"') or { 0 }]
				window: text.trim_space()
				skip:   odd_skip
			},
		]
	}
	mut open := -1
	for i in 0 .. text.len {
		if text[i] != `"` {
			continue
		}
		if open < 0 {
			open = i
			continue
		}
		quote := normalize(unwrapped(text, owner, open + 1, i))
		words := quote.fields().len
		if words > 0 {
			mut first := 0
			mut last := text.len
			for e in ends {
				if e <= open {
					first = e
				}
				if e > i {
					last = e
					break
				}
			}
			here := cites.filter(it.at >= first && it.at < last)
			near := here.any(it.section != '')
			if (words >= 4 && (literal == '' || here.len > 0)) || (words < 4 && near) {
				out << QuoteItem{
					line:   owner[open]
					quote:  quote
					window: text[first..last].trim_space()
					cites:  here
					skip:   if words < 4 { short_skip } else { literal }
					open:   open + offset
					close:  i + offset
				}
			}
		}
		open = -1
	}
	return out
}

// check_quote checks one quoted string of a new comment. An item with `skip` set, and a quote in a
// sentence that cites another RFC, is not checked, and the verdict says so.
fn check_quote(r Rfc, whole string, item QuoteItem) Verdict {
	label := if item.quote == '' {
		'the quotes of a comment block'
	} else {
		'quote "${item.quote}"'
	}
	if item.skip != '' {
		return Verdict{
			line: item.line
			text: label
			note: 'not checked: ${item.skip}'
		}
	}
	other := item.cites.filter(it.document != '' && it.document != r.name)
	if other.len > 0 {
		return Verdict{
			line: item.line
			text: label
			note: 'not checked: the sentence cites ${other[0].document}'
		}
	}
	mut scopes := []string{}
	mut lacking := []string{}
	mut headless := []string{}
	for c in item.cites {
		if c.section != '' && c.document == r.name {
			text := r.section_text(c.section) or {
				headless << c.section
				continue
			}
			scopes << text
			if !text.contains(item.quote) {
				lacking << '§${c.section}'
			}
		}
	}
	if scopes.len == 0 {
		if !whole.contains(item.quote) {
			return Verdict{
				line: item.line
				text: label
				flag: 'the quote is not in the file'
			}
		}
	} else if lacking.len == scopes.len {
		return Verdict{
			line: item.line
			text: label
			flag: 'the quote is not in the cited section'
		}
	} else if lacking.len > 0 {
		return Verdict{
			line: item.line
			text: label
			note: 'not checked: the quote is not in ${lacking.join(', ')}'
		}
	}
	// A section with no heading was not looked into, wherever else the quote was found.
	if headless.len > 0 {
		return Verdict{
			line: item.line
			text: label
			note: 'not checked: no heading ${headless.join(', ')} in the file'
		}
	}
	return Verdict{
		line: item.line
		text: label
	}
}

// rfc_verdicts runs the checks over the new citations and the new quotes of a file. A citation of
// another RFC, with no RFC or with no section gets a verdict with a note, and so does each quote
// that no check reaches or that is found but not checked, and then what `unread_of` finds that the reader did not take.
fn rfc_verdicts(r Rfc, units []Unit, old map[string]bool) []Verdict {
	mut out := []Verdict{}
	mut items := []QuoteItem{}
	mut by_unit := [][]QuoteItem{}
	for unit in units {
		by_unit << quote_items_of(unit)
		items << by_unit.last()
	}
	for row in rows_of(units).filter(it.key() !in old) {
		c := row.citation
		if c.section != '' && c.document == r.name {
			out << check_row(r, row, by_unit[row.unit].filter(it.covers(r, row)).map(it.quote))
			continue
		}
		// No check reaches this citation: say so, with the reason (rev 203, round 1).
		reason := if c.document != '' && c.document != r.name {
			'cites ${c.document}, the file is ${r.name}'
		} else if c.document == '' {
			'no RFC named for the section'
		} else {
			'no section named'
		}
		out << Verdict{
			line: row.line
			text: c.name()
			note: 'not checked: ${reason}'
		}
	}
	whole := normalize(joined_lines(r.lines))
	for item in items.filter(it.key() !in old) {
		out << check_quote(r, whole, item)
	}
	for u in unread_of(units).filter(it.key() !in old) {
		out << Verdict{
			line: u.line
			text: '"${u.sentence}"'
			note: 'not checked: not read: ${u.what}'
		}
	}
	return out
}

// quote_keys gives the key of each quote of a base copy.
fn quote_keys(units []Unit) []string {
	mut keys := []string{}
	for unit in units {
		for item in quote_items_of(unit) {
			keys << item.key()
		}
	}
	return keys
}

fn main() {
	mut args := []string{}
	mut rfc_path := ''
	mut prose := false
	mut i := 1
	for i < os.args.len {
		if os.args[i] == '--rfc' {
			if i + 1 >= os.args.len {
				eprintln('--rfc needs a file')
				exit(2)
			}
			rfc_path = os.args[i + 1]
			i += 2
			continue
		}
		if os.args[i] == '--prose' {
			prose = true
			i++
			continue
		}
		args << os.args[i]
		i++
	}
	if args.len < 1 {
		eprintln('usage: detect_cited_sections [--rfc <rfc_text_file>] [--prose] <file> [base_copy_or_empty]')
		exit(2)
	}
	file := args[0]
	base := args[1] or { '' }
	println('=== cited section detector: ${file} ===')
	lines := os.read_lines(file) or {
		eprintln('cannot read ${file}')
		exit(2)
	}
	markdown := prose || file.ends_with('.md')
	hash := ['.yml', '.yaml', '.sh'].any(file.ends_with(it))
	mut old := map[string]bool{}
	if base != '' {
		base_lines := os.read_lines(base) or {
			eprintln('cannot read ${base}')
			exit(2)
		}
		base_units := if rfc_path != '' {
			checked_units(base_lines, file, markdown, hash)
		} else {
			units_of(base_lines, markdown, hash)
		}
		for row in rows_of(base_units) {
			old[row.key()] = true
		}
		// Only `--rfc` lists quotes and what was not read.
		if rfc_path != '' {
			for key in quote_keys(base_units) {
				old[key] = true
			}
			for u in unread_of(base_units) {
				old[u.key()] = true
			}
		}
	}
	if rfc_path != '' {
		rfc := load_rfc(rfc_path) or {
			eprintln('cannot read ${rfc_path}')
			exit(2)
		}
		if rfc.name == '' {
			eprintln('${rfc_path} has no "Request for Comments:" line')
			exit(2)
		}
		mut verdicts := rfc_verdicts(rfc, checked_units(lines, file, markdown, hash), old)
		// Listed with or without a base copy: what the guess left out is in no key.
		if row := unread_file(file, markdown) {
			verdicts << row
		}
		mut flagged := 0
		mut unchecked := 0
		for n, v in verdicts {
			mut result := if v.ok != '' {
				v.ok
			} else {
				'ok (words found; the claim itself is read by a human)'
			}
			if v.flag != '' {
				flagged++
				result = 'FLAG: ' + v.flag
			} else if v.note != '' {
				unchecked++
				result = v.note
			}
			println('  [${n + 1}] line ${v.line + 1}: ${v.text} | ${result}')
		}
		// Every line printed as `not checked` is counted and makes the exit 1.
		if flagged == 0 && unchecked == 0 {
			println('RESULT: ${verdicts.len} check(s) against ${rfc.name}, none flagged.')
			exit(0)
		}
		skipped := if unchecked > 0 { ', ${unchecked} not checked' } else { '' }
		println('RESULT: ${flagged} of ${verdicts.len} check(s) against ${rfc.name} flagged${skipped}.')
		exit(1)
	}
	rows := rows_of(units_of(lines, markdown, hash)).filter(it.key() !in old)
	if rows.len == 0 {
		println('RESULT: no new sentence names a section.')
		exit(0)
	}
	for n, row in rows {
		println('  [${n + 1}] ${row}')
	}
	println('RESULT: ${rows.len} citation(s) in new sentences; quote the words of each section.')
	exit(1)
}
