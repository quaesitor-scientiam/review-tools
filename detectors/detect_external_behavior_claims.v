// detect_external_behavior_claims — lists the comment lines a change adds that
// state what another tool does: V's parser, checker or C backend, GCC, Clang,
// TCC, MSVC, or code the comment says it mirrors or matches. Each listed line
// is a claim the review must probe (vreview Angle I, comment ledger, rev 101),
// through every consumer the change names, not one.
//
// A comment line is new when its trimmed text does not occur as a comment line
// in the base copy. With no base copy (a new file) every comment line is new.
//
// Missed on vlang/v PR 31981 (adversarial round 7, 2026-11-08): four new
// comments made false claims about V ("an item starts after `;` or `,`, as V's
// parser forms it", "V accepts and ignores it", "only when a name follows").
//
// A Markdown file (`.md`) is user documentation of what the code does: every new
// prose line outside code fences is listed, whether or not it names a tool, since
// a docs sentence about a checker describes that checker's model of another tool.
// Missed on vlang/v PR 31407 (adversarial round 15, 2026-11-14): docs.md said an
// alignment directive between `rep` and a string instruction "ends the prefix",
// true only when it emits padding (`.p2align 0` emits none); no ledger row had it.
//
// An operating system or its C library is another tool too (rev 144): a comment that
// names Windows, Linux, the system or glibc states what they do. And a claim's
// subject can sit on another line of its comment block, so a new line is listed
// when any line of its block (consecutive whole-line `//` comments) names a tool.
// Missed on vlang/v PR 31848 (adversarial round 13, 2026-11-26): "without the dots
// and spaces at the end of each name", said of GetFullPathNameW in the doc comment
// of a new public function and beside a line that names Windows, is false for every
// name but the last; both comments were listed by no detector.
//
// A workflow or shell file (`.yml`, `.yaml`, `.sh`) has `#` comments, read like a V
// file's `//` ones, and the garbage collector V links (Boehm, libgc) is another tool
// too (rev 146). Missed on graphify a7b43ac (adversarial round of 2026-11-27): two
// comments in ci.yml said the warnings it counts are for "a large block it refused";
// Boehm prints that warning for a block it gives out, and no detector read the file.
//
// A listed line that says every, all, only, never or always is marked `[quantifier]`
// (rev 147): its ledger row quotes the condition from the tool's source. Missed on
// graphify gc-large-blocks (adversarial round 3, 2026-11-28): a ci.yml comment said
// Boehm warns of "every" large block with blacklisted pages; it warns on one path only.
//
// A listed line that is part of a sentence saying a thing is the one at a cited line
// ("a refused block is the abort at gc.c:18672") is marked `[identity]` (rev 148): its ledger
// row lists every other path the cited function has to the same outcome. Missed on graphify
// gc-large-blocks (adversarial round 4, 2026-11-28): GC_alloc_large also refuses a block by
// returning NULL two lines later, and the check of the comment only opened the cited line.
//
// This is an enumerate-and-verify aid: a listed line is a candidate, not a bug.
// It reads whole-line comments only; a trailing comment after code is not listed.
//
// Usage: detect_external_behavior_claims <file> [base_copy_or_empty]
// Exit: 1 = at least one new claim line listed; 0 = none; 2 = usage error.
module main

import os

const tool_words = ['V', "V's", 'GCC', "GCC's", 'gcc', 'Clang', 'clang', 'TCC', 'tcc', 'MSVC',
	'cgen', 'checker', "checker's", 'parser', "parser's", 'mirrors', 'mirror', 'matches', 'Boehm',
	"Boehm's", 'libgc', 'bdwgc', 'GC']

// system_words are the systems of V's target list (vlib/v/pref/os_targets.v, as
// written in prose) and the names of their C libraries and interfaces.
const system_words = ['Windows', "Windows'", 'Linux', "Linux's", 'macOS', 'Darwin', 'iOS', 'FreeBSD',
	'OpenBSD', 'NetBSD', 'DragonFly', 'BSD', 'BSDs', 'Solaris', 'QNX', 'Haiku', 'SerenityOS', 'Vinix',
	'Emscripten', 'Android', 'Termux', 'WSL', 'POSIX', 'glibc', 'musl', 'Bionic', 'libc', 'kernel',
	"kernel's"]

const tool_phrases = ['C backend', 'default V', 'as V ', 'like V ', 'the system', 'The system',
	'system call', 'Plan 9']

// comment_text is the text of a whole-line comment: `//` in a V file, `#` (not a
// `#!` line) in a workflow or shell file (`hash`).
fn comment_text(line string, hash bool) ?string {
	trimmed := line.trim_space()
	if hash {
		if trimmed.starts_with('#') && !trimmed.starts_with('#!') {
			return trimmed.trim_left('#').trim_space()
		}
		return none
	}
	if trimmed.starts_with('//') {
		return trimmed.trim_left('/').trim_space()
	}
	return none
}

// hash_comments reports whether `file` takes `#` comments: a workflow or shell file.
fn hash_comments(file string) bool {
	return file.ends_with('.yml') || file.ends_with('.yaml') || file.ends_with('.sh')
}

// claim_lines maps each line index to the text that can hold a claim: a whole-line
// comment in a V, workflow or shell file, a prose line outside ``` fences in a
// Markdown file.
fn claim_lines(lines []string, markdown bool, hash bool) map[int]string {
	mut out := map[int]string{}
	mut fenced := false
	for i, line in lines {
		if markdown {
			trimmed := line.trim_space()
			if trimmed.starts_with('```') {
				fenced = !fenced
				continue
			}
			if !fenced && trimmed != '' {
				out[i] = trimmed
			}
		} else if text := comment_text(line, hash) {
			out[i] = text
		}
	}
	return out
}

// c_phrases say what the C language or its compiler does (rev 154). The bare word C is
// left out: code that binds C names it in most comments (`C.puts`, a C type). Missed on
// graphify gc-giant-blocks (adversarial round 1, 2026-12-01): "C has one namespace, so its
// nearest declarations are the ones ... one the caller can see none of is undeclared" was
// listed by no run, and V refuses a C call that no file declares.
const c_phrases = ['C has', "C's", 'in C ', 'C namespace', 'C compiler', 'C standard']

// names_c_language reports whether `text` holds a phrase of c_phrases at the start of a word:
// `ABC has` is no claim about C.
fn names_c_language(text string) bool {
	for phrase in c_phrases {
		mut from := 0
		for from < text.len {
			at := text.index_after(phrase, from) or { break }
			if at == 0 || !(text[at - 1].is_letter() || text[at - 1].is_digit()
				|| text[at - 1] in [`_`, `.`]) {
				return true
			}
			from = at + 1
		}
	}
	return false
}

fn names_another_tool(text string) bool {
	if names_c_language(text) {
		return true
	}
	for phrase in tool_phrases {
		if text.contains(phrase) {
			return true
		}
	}
	for raw in text.split(' ') {
		word := raw.trim('.,;:()[]`\'"!?')
		if word in tool_words || word in system_words {
			return true
		}
	}
	return false
}

// quantifiers are the words that make a line a claim about every case (rev 147): its
// ledger row quotes the condition the word summarises.
const quantifiers = ['every', 'Every', 'all', 'All', 'only', 'Only', 'never', 'Never', 'always',
	'Always']

// has_quantifier reports whether `text` has a quantifier as a whole word.
fn has_quantifier(text string) bool {
	for raw in text.split(' ') {
		if raw.trim('.,;:()[]`\'"!?') in quantifiers {
			return true
		}
	}
	return false
}

// identity_verbs are the words that make a sentence say a thing IS a cited one (rev 148).
const identity_verbs = [' is the ', ' is a ', ' is an ', ' are the ', ' is one ']

// cites_a_line reports whether `text` cites a line, `file.c:123` or `:123`.
fn cites_a_line(text string) bool {
	for i in 0 .. text.len - 1 {
		if text[i] == `:` && text[i + 1].is_digit() {
			return true
		}
	}
	return false
}

// identity_lines gives the indexes of the comment lines that hold part of a sentence saying
// something is a thing at a cited line ("a refused block is the abort at gc.c:18672"). Such a
// sentence names one path; the cited function can have others to the same outcome (rev 148). A
// sentence ends at `. `, `; ` or the end of its comment block, so one that runs over two lines
// is found as one.
fn identity_lines(lines []string, hash bool) map[int]bool {
	mut out := map[int]bool{}
	mut start := 0
	for start < lines.len {
		if _ := comment_text(lines[start], hash) {
		} else {
			start++
			continue
		}
		mut text := ''
		mut owner := []int{} // owner[k] is the line index of text[k]
		mut end := start
		for end < lines.len {
			t := comment_text(lines[end], hash) or { break }
			for _ in 0 .. t.len + 1 {
				owner << end
			}
			text += t + ' '
			end++
		}
		mut from := 0
		for k := 0; k <= text.len; k++ {
			at_end := k == text.len
			if !at_end && !((text[k] == `.` || text[k] == `;`) && k + 1 < text.len
				&& text[k + 1] == ` `) {
				continue
			}
			sentence := ' ' + text[from..k] + ' '
			if cites_a_line(sentence) && identity_verbs.any(sentence.contains(it)) {
				for p in from .. k {
					out[owner[p]] = true
				}
			}
			from = k + 1
		}
		start = end
	}
	return out
}

// blocks_naming_a_tool gives the indexes of the comment lines whose block, a run of
// consecutive whole-line comments, has a line that names another tool.
fn blocks_naming_a_tool(lines []string, hash bool) map[int]bool {
	mut out := map[int]bool{}
	mut start := 0
	for start < lines.len {
		if _ := comment_text(lines[start], hash) {
		} else {
			start++
			continue
		}
		mut end := start
		mut names := false
		for end < lines.len {
			text := comment_text(lines[end], hash) or { break }
			if names_another_tool(text) {
				names = true
			}
			end++
		}
		if names {
			for i in start .. end {
				out[i] = true
			}
		}
		start = end
	}
	return out
}

fn main() {
	if os.args.len < 2 {
		eprintln('usage: detect_external_behavior_claims <file> [base_copy_or_empty]')
		exit(2)
	}
	file := os.args[1]
	base := if os.args.len > 2 { os.args[2] } else { '' }
	println('=== external-behaviour claim detector: ${file} ===')
	lines := os.read_lines(file) or {
		eprintln('cannot read ${file}')
		exit(2)
	}
	markdown := file.ends_with('.md')
	hash := hash_comments(file)
	mut old := map[string]bool{}
	if base != '' {
		base_lines := os.read_lines(base) or { []string{} }
		for _, text in claim_lines(base_lines, markdown, hash) {
			old[text] = true
		}
	}
	texts := claim_lines(lines, markdown, hash)
	in_naming_block := if markdown { map[int]bool{} } else { blocks_naming_a_tool(lines, hash) }
	in_identity := if markdown { map[int]bool{} } else { identity_lines(lines, hash) }
	mut found := 0
	for i in 0 .. lines.len {
		text := texts[i] or { continue }
		if text in old || (!markdown && !names_another_tool(text) && !in_naming_block[i]) {
			continue
		}
		mut mark := if has_quantifier(text) { ' [quantifier]' } else { '' }
		if in_identity[i] {
			mark += ' [identity]'
		}
		println('  line ${i + 1}: ${text}${mark}')
		found++
	}
	if found == 0 {
		println('RESULT: no new comment line states what another tool does.')
		exit(0)
	}
	println('RESULT: ${found} new comment line(s) state what another tool does; probe each one.')
	exit(1)
}
