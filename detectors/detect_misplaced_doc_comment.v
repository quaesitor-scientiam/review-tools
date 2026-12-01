// detect_misplaced_doc_comment — lists the functions of a V file whose doc comment a change
// left on the wrong function: a `fn` whose comment block (the whole-line `//` comments directly
// above it, attribute lines `@[...]` between them skipped) does not start with the function's own
// name, and a `fn` that has no such block where the base copy gave it one. Only what the base
// copy does not already show is listed, so a file's older cases stay quiet. A `test_` function
// is not held to the name (its comment says what it shows), and a declaration that occurs twice
// in either copy (functions in a test's source strings) is not checked for a lost comment.
//
// Missed on graphify gc-large-blocks (adversarial round 4, 2026-11-28): the new `merge_parsed`
// was put between `build_graph_with_library`'s doc comment and that function. The two comments
// ran together on `merge_parsed`, which then opened with the other function's description, and
// the public `build_graph_with_library` was left with none. vreview's doc-comment rule covered a
// `pub fn` the diff adds or whose signature it changes; this one's signature did not change.
//
// It also lists a function whose body differs from the base copy's while its doc comment is the
// same (rev 154): the comment describes the old body until it is read against the new one. Only a
// function declared once in each copy is compared, so a renamed one is not. Missed on graphify
// gc-giant-blocks (adversarial round 1, 2026-12-01): c_binding_callee was made to return none for
// split ids, and its unchanged doc comment still said the call reaches each copy through
// variants_of.
//
// Usage: detect_misplaced_doc_comment <file> [base_copy_or_empty]
// Exit: 1 = at least one function listed; 0 = none; 2 = usage error.
module main

import os

struct Doc {
	key         string // the declaration up to the name: `fn (mut o Out) spill`, `pub fn save`
	name        string
	line        int    // 1-based line of the `fn`
	first       string // the first line of its comment block, '' when it has none
	block       string // the whole comment block, '' when it has none
	block_start int    // 1-based lines of the block's first and last comment line
	block_end   int
	body        string // the `fn` line through the first line that is `}` alone
}

// body_of is the text of the function whose `fn` line is lines[i]: through the first later line
// that is `}` alone, or the `fn` line only when it closes its own body (`fn f() {}`).
fn body_of(lines []string, i int) string {
	if lines[i].trim_right('\r').ends_with('}') {
		return lines[i].trim_right('\r')
	}
	mut j := i + 1
	for j < lines.len && lines[j].trim_right('\r') != '}' {
		j++
	}
	end := if j < lines.len { j } else { lines.len - 1 }
	return lines[i..end + 1].map(it.trim_right('\r')).join('\n')
}

// fn_header gives the key and name of a top-level `fn` or `pub fn` line, or none.
fn fn_header(line string) ?(string, string) {
	mut rest := ''
	mut lead := ''
	if line.starts_with('fn ') {
		lead = 'fn '
	} else if line.starts_with('pub fn ') {
		lead = 'pub fn '
	} else {
		return none
	}
	rest = line[lead.len..]
	if rest.starts_with('C.') || rest.starts_with('JS.') {
		return none // a declaration of a C or JS function, documented by its library
	}
	mut receiver := ''
	if rest.starts_with('(') {
		close := rest.index(')') or { return none }
		receiver = rest[..close + 1] + ' '
		rest = rest[close + 1..].trim_left(' ')
	}
	mut end := 0
	for end < rest.len && (rest[end].is_letter() || rest[end].is_digit() || rest[end] == `_`) {
		end++
	}
	if end == 0 {
		return none
	}
	name := rest[..end]
	return lead + receiver + name, name
}

// docs lists every top-level function of `lines` with its comment block (its first line, the whole
// block and where it stands) and its body.
fn docs(lines []string) []Doc {
	mut out := []Doc{}
	for i, raw in lines {
		line := raw.trim_right('\r')
		key, name := fn_header(line) or { continue }
		mut j := i - 1
		for j >= 0 && lines[j].trim_space().starts_with('@[') {
			j--
		}
		last := j // the block's last comment line, when there is a block
		mut start := j + 1
		for j >= 0 && lines[j].trim_space().starts_with('//') {
			start = j
			j--
		}
		// start is i when nothing is above the fn, and the fn line is no comment
		first := if lines[start].trim_space().starts_with('//') {
			lines[start].trim_space()
		} else {
			''
		}
		block := if first != '' {
			lines[start..last + 1].map(it.trim_space()).join('\n')
		} else {
			''
		}
		out << Doc{
			key:         key
			name:        name
			line:        i + 1
			first:       first
			block:       block
			block_start: start + 1
			block_end:   last + 1
			body:        body_of(lines, i)
		}
	}
	return out
}

// starts_with_name reports whether a comment line begins with `name` as a whole word.
fn starts_with_name(first string, name string) bool {
	text := first.trim_left('/').trim_space().trim_left('`')
	if !text.starts_with(name) {
		return false
	}
	return text.len == name.len || !(text[name.len].is_letter() || text[name.len].is_digit()
		|| text[name.len] == `_`)
}

fn main() {
	if os.args.len < 2 {
		eprintln('usage: detect_misplaced_doc_comment <file> [base_copy_or_empty]')
		exit(2)
	}
	file := os.args[1]
	base := if os.args.len > 2 { os.args[2] } else { '' }
	println('=== misplaced doc comment detector: ${file} ===')
	lines := os.read_lines(file) or {
		eprintln('cannot read ${file}')
		exit(2)
	}
	mut old_wrong := map[string]bool{} // key + first line of a block that was already another's
	mut old_doc := map[string]bool{} // keys that had a block in the base copy
	mut old_count := map[string]int{}
	mut old_of := map[string]Doc{}
	if base != '' {
		base_lines := os.read_lines(base) or { []string{} }
		for d in docs(base_lines) {
			old_count[d.key]++
			old_of[d.key] = d
			if d.first != '' {
				old_doc[d.key] = true
				// every block is recorded: a head block with the same key and first line gets the
				// same verdict, so only an already wrong one is ever matched
				old_wrong[d.key + '\n' + d.first] = true
			}
		}
	}
	head := docs(lines)
	mut count := map[string]int{}
	for d in head {
		count[d.key]++
	}
	mut found := 0
	for d in head {
		if d.first == '' {
			// A key declared twice (a test's source text holds functions of the same name) can
			// not be matched to its base twin, so it is not reported as having lost its comment.
			if old_doc[d.key] && count[d.key] == 1 && old_count[d.key] == 1 {
				println('  line ${d.line}: `${d.key}` has no doc comment; the base copy gave it one')
				found++
			}
			continue
		}
		// A test's comment says what it shows, not its name.
		if !d.name.starts_with('test_') && !starts_with_name(d.first, d.name)
			&& !old_wrong[d.key + '\n' + d.first] {
			println('  line ${d.line}: `${d.key}`: its comment block starts `${d.first}`, not with `${d.name}`')
			found++
		}
		// A body that changed under a comment that did not (rev 154): the comment describes the
		// old body until someone reads it against the new one. Missed on graphify gc-giant-blocks
		// (adversarial round 1, 2026-12-01): c_binding_callee returned none for split ids, and its
		// doc comment still said the call reaches each copy through variants_of.
		if count[d.key] == 1 && old_count[d.key] == 1 {
			old := old_of[d.key] or { continue }
			if old.block == d.block && old.body != d.body {
				println('  line ${d.line}: `${d.key}`: its body changed and its doc comment did not; read lines ${d.block_start}-${d.block_end} against the new body')
				found++
			}
		}
	}
	if found == 0 {
		println('RESULT: no function lost its doc comment, got another one, or changed under an unchanged one.')
		exit(0)
	}
	println('RESULT: ${found} function(s) with a misplaced or unread doc comment; read each block.')
	exit(1)
}
