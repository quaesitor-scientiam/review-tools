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
// Usage: detect_cited_sections [--rfc <rfc_text_file>] [--prose] <file> [base_copy_or_empty]
// Exit: 1 = at least one citation listed; 0 = none; 2 = usage error.
// With `--rfc` (rev 195) the new sentences are checked against that RFC text, and exit 1 means a
// check flagged or a citation or quote was not checked; see the `--rfc mode` block below.
module main

import os

// Unit is a text that is read as a whole: a block of comment lines, a paragraph or a line of
// code. `owner` holds the line index of each byte of `text`.
struct Unit {
mut:
	text  string
	owner []int
	prose bool // a block of comment lines or a paragraph, not a line of code
}

// Citation is one section, or one document named without a section (`section` is empty).
// `document` is empty when no RFC is named for the section.
struct Citation {
	at       int
	end      int // the byte behind the section number, or behind the RFC name
	document string
	section  string
}

// Row is one citation with the sentence it stands in.
struct Row {
	line     int
	citation Citation
	sentence string
	together int    // the sections in the sentence
	before   string // the sentence up to the citation
	after    string // the sentence from the citation on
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
			out << Citation{
				at:       i
				end:      end
				document: name
			}
			i = end
			continue
		}
		if numbers, end := sections_at(text, lower, i) {
			named := document_behind(lower, end) or { document }
			for number in numbers {
				out << Citation{
					at:       i
					end:      end
					document: named
					section:  number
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
				rows << Row{
					line:     unit.owner[c.at]
					citation: c
					sentence: unit.text[from..end].trim_space()
					together: sections.len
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

// ---- --rfc mode (rev 195) --------------------------------------------------------------------
// With `--rfc <file>` each NEW sentence is checked against the text of one RFC:
//  1. a section of that RFC that it cites has a heading in the file;
//  2. a quoted string of four or more words is in the file (whitespace collapsed, a hyphen that
//     ends a line joined to the next word), and inside the cited section when the sentence cites
//     one of that RFC;
//  3. the words of five or more letters next to a cite, without the common words of
//     `claim_stop_words`, occur in the text of the cited section. The words are the ones behind the
//     cite (after a `:` or `,` too), else the ones before it.
// Nothing is skipped quietly (rev 195, round 1): a citation or a quote that no check reached gets a
// line that says `not checked:` and why, the RESULT line counts them, and the exit is 1. Those are
// a cite of another RFC, a cite that names no RFC, an RFC named with no section, a cite with no word
// of five letters next to it, a quote in a sentence that cites another RFC, a quote in a string
// literal of a line of code that cites a section, and a comment block with an odd number of double
// quote marks (the pairs cannot be told). A section ends at the next heading of its depth or
// above, or at an unnumbered heading in column 0 (`Acknowledgements`, `Author's Address`). A quote
// in a trailing comment is checked like one in a comment line. `--prose` reads the file as text that
// wraps over lines (a commit message, a PR body), as a `.md` file is. Check 3 finds a missing word,
// not a true claim: a word that is there says only that the claim may be in the section. Common
// verbs of citing (`lists`, `holds`, `gives`) are in `claim_stop_words`; another verb the section
// does not use is a false flag to read. A quote that crosses a page break is read without the
// footer and header lines of the page (`is_page_furniture`). The base copy leaves out the quotes and
// citations it already holds.
// Missed on vlang/v branch claude/quic-server-hello-alerts (adversarial round 2, 2026-12-23): a
// test comment said "RFC 9846 section 6.2 gives each alert a number"; section 6.2 has the
// descriptions and the numbers are in the enum of section 6.

const claim_stop_words = ['section', 'sections', 'which', 'their', 'these', 'those', 'there', 'where',
	'would', 'should', 'could', 'about', 'after', 'before', 'other', 'every', 'gives', 'giving',
	'given', 'states', 'stated', 'says', 'requires', 'defines', 'allows', 'means', 'makes', 'under',
	'while', 'being', 'shall', 'tells', 'named', 'names', 'again', 'lists', 'listed', 'holds',
	'describes', 'specifies', 'contains', 'covers', 'shows', 'mentions', 'using']

// Heading is one numbered heading of an RFC text: `6.2.  Error Alerts` or `Appendix A.  Title`.
struct Heading {
	number string
	depth  int
	line   int
}

// Rfc is the text of one RFC: its name (`RFC 9846`), its lines and its numbered headings.
struct Rfc {
	name     string
	lines    []string
	headings []Heading
}

// heading_of reads a numbered heading. Only a line that starts in column 0 is one; the table of
// contents and the body are indented.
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
// (`Eastlake  Standards Track  [Page 6]`, `RFC 6066  TLS Extension Definitions  January 2011`, which a
// real RFC starts with a form feed). They stand inside a quoted sentence that crosses a page, so
// they are left out.
fn is_page_furniture(line string) bool {
	// The header of a real RFC page starts with the form feed that ends the page before it.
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

// normalize collapses every run of white space to one space and joins a hyphen that ends a line
// to the next word (`pre-` and `shared` read `pre-shared`): an RFC text breaks lines at hyphens.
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
		return normalize(r.lines[h.line..stop].join(' '))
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
// that), cut into clauses at `;`, `,`, `:`, a bracket and the words `and`, `but` and `or`. A clause without a claim verb is not read. None means
// that no clause has a verb and a word, and the caller says so. The verb list is written from
// the verbs of the cite sentences of vlang/v commit 73a48df3b4, not from a system list.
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
// with no heading in the file is a flag; one with no claim word beside it is covered when a quote
// of its sentence is checked (`covered`) and else not checked.
fn check_row(r Rfc, row Row, covered bool) Verdict {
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
		if covered {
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

// QuoteItem is one string in double quotes with four or more words, found in a block of comment
// lines. `window` holds the sentences it stands in (more than one when the quote crosses a full
// stop) and `cites` the citations of those sentences, with the document of the whole block
// carried to them as `citations_of` does.
//
// `skip` is set for an item that no check reaches: the reason is the text after `not checked: `.
struct QuoteItem {
	line   int
	quote  string
	window string
	cites  []Citation
	skip   string
}

// key is what makes two quotes the same in two versions of a file.
fn (q QuoteItem) key() string {
	return 'q|${q.quote}|${q.window}'
}

// covers reports whether this quote is checked against the RFC `r` and stands in the sentence of
// `row`: then a cite in that sentence that has no claim words only says where the quote stands, and
// the check of the quote is its check. A quote that is skipped, or that stands in a sentence which
// cites another RFC, covers nothing. The sentences are compared as texts, either one inside the
// other: a quote that crosses a full stop has a window of two sentences, and a quote in a trailing
// comment has a window without the code before it.
fn (q QuoteItem) covers(r Rfc, row Row) bool {
	if q.skip != '' || q.cites.any(it.document != '' && it.document != r.name) {
		return false
	}
	return q.window.contains(row.sentence) || row.sentence.contains(q.window)
}

const literal_skip = 'the quote is a string literal of a line of code'
const odd_skip = 'odd number of double quote marks in the comment block'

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
// are items with `skip` set when the sentence they stand in cites a section.
fn quote_items_of(unit Unit) []QuoteItem {
	if unit.prose {
		return paired_quotes(unit.text, unit.owner, '')
	}
	cut := comment_start(unit.text)
	mut out := paired_quotes(unit.text[..cut], unit.owner[..cut], literal_skip)
	if cut < unit.text.len {
		out << paired_quotes(unit.text[cut + 2..], unit.owner[cut + 2..], '')
	}
	return out
}

// paired_quotes pairs the double quotes of `text` in order and gives each pair of four or more
// words. With `literal` empty the text is a comment: an odd number of quote marks makes the pairs
// unknowable, so one item with `skip` set stands for the whole text and no quote is read. With
// `literal` set the text is code: a pair counts only when its sentence cites a section, and the
// item carries `literal` as its `skip`.
fn paired_quotes(text string, owner []int, literal string) []QuoteItem {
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
		quote := normalize(text[open + 1..i])
		if quote.fields().len >= 4 {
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
			if literal == '' || here.len > 0 {
				out << QuoteItem{
					line:   owner[open]
					quote:  quote
					window: text[first..last].trim_space()
					cites:  here
					skip:   literal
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
	for c in item.cites {
		if c.section != '' && c.document == r.name {
			scopes << (r.section_text(c.section) or { continue })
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
	} else if !scopes.any(it.contains(item.quote)) {
		return Verdict{
			line: item.line
			text: label
			flag: 'the quote is not in the cited section'
		}
	}
	return Verdict{
		line: item.line
		text: label
	}
}

// rfc_verdicts runs the checks over the new citations and the new quotes of a file. A citation of
// another RFC, with no RFC or with no section gets a verdict with a note, and so does each quote
// that no check reaches: nothing is left out.
fn rfc_verdicts(r Rfc, lines []string, markdown bool, hash bool, old map[string]bool) []Verdict {
	mut out := []Verdict{}
	mut items := []QuoteItem{}
	for unit in units_of(lines, markdown, hash) {
		items << quote_items_of(unit)
	}
	for row in rows_of(lines, markdown, hash).filter(it.key() !in old) {
		c := row.citation
		if c.section != '' && c.document == r.name {
			out << check_row(r, row, items.any(it.covers(r, row)))
			continue
		}
		// No check reaches this citation: say so, with the reason (rev 195, round 1).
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
	whole := normalize(r.lines.join(' '))
	for item in items.filter(it.key() !in old) {
		out << check_quote(r, whole, item)
	}
	return out
}

// quote_keys gives the key of each quote of a base copy.
fn quote_keys(lines []string, markdown bool, hash bool) []string {
	mut keys := []string{}
	for unit in units_of(lines, markdown, hash) {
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
		for row in rows_of(base_lines, markdown, hash) {
			old[row.key()] = true
		}
		for key in quote_keys(base_lines, markdown, hash) {
			old[key] = true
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
		verdicts := rfc_verdicts(rfc, lines, markdown, hash, old)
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
		// A run that skipped something is not clean: the skipped lines are counted and the exit is 1.
		if flagged == 0 && unchecked == 0 {
			println('RESULT: ${verdicts.len} check(s) against ${rfc.name}, none flagged.')
			exit(0)
		}
		skipped := if unchecked > 0 { ', ${unchecked} not checked' } else { '' }
		println('RESULT: ${flagged} of ${verdicts.len} check(s) against ${rfc.name} flagged${skipped}.')
		exit(1)
	}
	rows := rows_of(lines, markdown, hash).filter(it.key() !in old)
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
