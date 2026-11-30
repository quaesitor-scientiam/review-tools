// detect_inband_marker — lists the places where a change adds an in-band marker to text that is
// written out. A marker is a string that the module appends to a value (`x += ' ' + tag`,
// `y := line + tag`, `return s + tag`): a const of the module or a literal (raw and C literals
// included), and either shaped like a comment (it starts with `/*`, `<!--`, `//` or `-- `) or
// tested for somewhere in the module (`ends_with`, `contains`, `starts_with`, `index`, `count`).
// A literal of fewer than three characters, once spaces are trimmed, is a separator, not a
// marker. Three cases are listed, only for lines the base copy does not already have:
//
//   - the marker is appended and nothing in the module removes it (`replace`, `replace_once`,
//     `all_before`, `all_before_last`, `all_after`, `all_after_last`, `trim_string_right`,
//     `trim_right`): every reader of that text in the tree then sees it, and each needs a run
//     with a line that carries it;
//   - the marked value is written in a run of writes to the same receiver (`g.out.writeln(a)`,
//     `g.out.writeln(marked)`, `g.out.writeln(b)`, or `out << x` lines): code that picks lines
//     by the marker moves that one line and leaves the lines written with it behind;
//   - a line tests for the marker together with another condition (`&&`, `||`) in a function
//     that does not remove it: a line that carries the marker and fails the other condition is
//     written on with the marker still in it.
//
// The module is the target file and every other `.v` file in its folder, so a const defined in a
// sibling file is resolved. A base copy is named so that it is not one of them (`x.v.base`).
//
// Missed on vlang/v PR 33063 (adversarial round 3, 2026-11-30): FastC appended
// `/* v:preinclude */` to each `#preinclude` line so that a later pass could move it. The pass
// kept an Objective-C `.m` line in place with the marker, and a preinclude in a C conditional was
// never visited; two readers (`arg.trim('"')`) then lost the path and TinyCC compiled the `.m`
// file. The atomic.h branch wrote the marked include between `#define inline` and `#undef inline`,
// and the pass moved the include alone. vreview's "changed representation has consumers" rule was
// applied from a list of four readers, judged by reading.
//
// Usage: detect_inband_marker <file> [base_copy_or_empty]
// Exit: 1 = at least one place listed; 0 = none; 2 = usage error.
module main

import os

const comment_prefixes = ['/*', '<!--', '//', '-- ']

const test_calls = ['.ends_with(', '.contains(', '.starts_with(', '.index(', '.count(']

const strip_calls = ['.replace(', '.replace_once(', '.all_before(', '.all_before_last(', '.all_after(',
	'.all_after_last(', '.trim_string_right(', '.trim_right(']

const write_calls = ['.writeln(', '.write_string(', '.write(']

const assign_ops = [' += ', ' := ', ' = ']

struct Append {
	line   int    // 1-based
	target string // the value the marker is appended to; '' for a `return`
	marker string // the operand as written: a const name or a literal
}

// is_ident_char reports whether `c` is an ASCII letter, a digit or `_`.
fn is_ident_char(c u8) bool {
	return c.is_letter() || c.is_digit() || c == `_`
}

// has_token reports whether `name` occurs in `text` as a whole identifier.
fn has_token(text string, name string) bool {
	mut from := 0
	for {
		at := text.index_after(name, from) or { return false }
		end := at + name.len
		if (at == 0 || !is_ident_char(text[at - 1])) && (end == text.len || !is_ident_char(text[end])) {
			return true
		}
		from = at + 1
	}
	return false
}

// literal_value returns the text of a one-line string literal (`'x'`, `"x"`, `r'x'`, `c'x'`),
// or none.
fn literal_value(op string) ?string {
	s := if op.starts_with('r') || op.starts_with('c') { op[1..] } else { op }
	if s.len < 2 || (s[0] != `'` && s[0] != `"`) || s[s.len - 1] != s[0] {
		return none
	}
	return s[1..s.len - 1]
}

// module_consts maps each string const of the module to its values: one per file that declares
// it, as a const of one name can be declared once per platform file.
fn module_consts(files [][]string) map[string][]string {
	mut out := map[string][]string{}
	for lines in files {
		mut in_block := false
		for raw in lines {
			line := raw.trim_space()
			if line in ['const (', 'pub const ('] {
				in_block = true
				continue
			}
			if line == ')' {
				in_block = false
				continue
			}
			mut decl := line
			if line.starts_with('const ') {
				decl = line['const '.len..]
			} else if line.starts_with('pub const ') {
				decl = line['pub const '.len..]
			} else if !in_block {
				continue
			}
			value := literal_value(decl.all_after(' = ').trim_space()) or { continue }
			out[decl.all_before(' = ').trim_space()] << value
		}
	}
	return out
}

// appends lists the lines of `lines` that append a string operand to a value: `x += y`, or an
// assignment (`:=`, `=`) or a `return` whose right side joins operands with ` + `.
fn appends(lines []string) []Append {
	mut out := []Append{}
	for i, raw in lines {
		code := raw.trim_space()
		if code.starts_with('//') {
			continue
		}
		mut target := ''
		mut rhs := ''
		mut joins := false // `x += y` appends y; the other forms append only what follows a ` + `
		for op in assign_ops {
			if code.contains(op) {
				target = code.all_before(op).trim_space().trim_string_left('mut ')
				rhs = code.all_after(op)
				joins = op == ' += '
				break
			}
		}
		if target == '' {
			if !code.starts_with('return ') {
				continue
			}
			rhs = code['return '.len..]
		}
		if !joins && !rhs.contains(' + ') {
			continue
		}
		for part in rhs.split(' + ') {
			out << Append{
				line:   i + 1
				target: target
				marker: part.trim_space()
			}
		}
	}
	return out
}

// comment_shaped reports whether `value` reads as a comment in some language.
fn comment_shaped(value string) bool {
	v := value.trim_space()
	return comment_prefixes.any(v.starts_with(it) && v.len > it.len)
}

// calls_with reports whether `text` calls one of `calls` with `marker` as its whole first
// argument.
fn calls_with(text string, calls []string, marker string) bool {
	for call in calls {
		mut from := 0
		for {
			at := text.index_after(call + marker, from) or { break }
			end := at + call.len + marker.len
			if end == text.len || !is_ident_char(text[end]) {
				return true
			}
			from = at + 1
		}
	}
	return false
}

// is_marker reports whether the operand `op` is an in-band marker of the module: something the
// module appends to a value (`appended`), shaped like a comment or tested for.
fn is_marker(op string, consts map[string][]string, module_text string, appended map[string]bool) bool {
	if !appended[op] {
		return false
	}
	if value := literal_value(op) {
		if value.trim_space().len < 3 {
			// a separator such as `' '` or `', '` that the module also tests for is not a marker
			return false
		}
		return comment_shaped(value) || calls_with(module_text, test_calls, op)
	}
	values := consts[op] or { return false }
	return values.any(comment_shaped(it)) || calls_with(module_text, test_calls, op)
}

// function_span returns the first and last 0-based line of the top-level function holding `idx`:
// from the nearest `fn` or `pub fn` line above it (the first line of the file when there is
// none) to the next line that is a lone `}`.
fn function_span(lines []string, idx int) (int, int) {
	mut start := idx
	for start > 0 && !lines[start].starts_with('fn ') && !lines[start].starts_with('pub fn ') {
		start--
	}
	mut end := idx
	for end < lines.len - 1 && lines[end] != '}' {
		end++
	}
	return start, end
}

// write_target returns the receiver and the argument text of a write on `code` (`g.out` and
// `x)` for `g.out.writeln(x)`, `out` and `x` for `out << x`), or none.
fn write_target(code string) ?(string, string) {
	for call in write_calls {
		if at := code.index(call) {
			return code[..at], code[at + call.len..]
		}
	}
	if code.contains(' << ') {
		return code.all_before(' << '), code.all_after(' << ')
	}
	return none
}

// neighbour returns the code of the nearest line before (step -1) or after (step 1) `idx` that
// is neither blank nor a comment, within [lo, hi], or ''.
fn neighbour(lines []string, idx int, step int, lo int, hi int) string {
	mut j := idx + step
	for j >= lo && j <= hi {
		code := lines[j].trim_space()
		if code != '' && !code.starts_with('//') {
			return code
		}
		j += step
	}
	return ''
}

// tested_operands returns the first argument of every test call on `code`.
fn tested_operands(code string) []string {
	mut out := []string{}
	for call in test_calls {
		mut from := 0
		for {
			at := code.index_after(call, from) or { break }
			out << code[at + call.len..].all_before(')').trim_space()
			from = at + 1
		}
	}
	return out
}

fn main() {
	if os.args.len < 2 {
		eprintln('usage: detect_inband_marker <file> [base_copy_or_empty]')
		exit(2)
	}
	file := os.args[1]
	base := if os.args.len > 2 { os.args[2] } else { '' }
	println('=== in-band marker detector: ${file} ===')
	lines := os.read_lines(file) or {
		eprintln('cannot read ${file}')
		exit(2)
	}
	mut old := map[string]bool{}
	for l in os.read_lines(base) or { []string{} } {
		old[l.trim_space()] = true
	}
	mut files := [lines]
	abs_file := os.real_path(file)
	dir := os.dir(abs_file)
	for name in os.ls(dir) or { []string{} } {
		path := os.join_path(dir, name)
		if name.ends_with('.v') && os.real_path(path) != abs_file {
			files << os.read_lines(path) or { continue }
		}
	}
	consts := module_consts(files)
	module_text := files.map(it.join('\n')).join('\n')
	mut appended := map[string]bool{}
	for f in files {
		for a in appends(f) {
			appended[a.marker] = true
		}
	}
	mut found := 0
	mut reported := map[string]bool{}
	// Cases 1 and 2: the markers this file appends.
	for a in appends(lines) {
		if old[lines[a.line - 1].trim_space()] || !is_marker(a.marker, consts, module_text, appended) {
			continue
		}
		if !reported['strip ${a.marker}'] && !calls_with(module_text, strip_calls, a.marker) {
			reported['strip ${a.marker}'] = true
			println('  line ${a.line}: marker `${a.marker}` is added to text, and nothing in the module removes it: list every reader of that text in the tree (grep its raw shape, not the names you know) and run each with a line that carries the marker')
			found++
		}
		lo, hi := function_span(lines, a.line - 1)
		for j in a.line .. hi + 1 {
			recv, arg := write_target(lines[j].trim_space()) or { continue }
			if a.target == '' || !has_token(arg, a.target) || reported['group ${j}'] {
				continue
			}
			above, _ := write_target(neighbour(lines, j, -1, lo, hi)) or { '', '' }
			below, _ := write_target(neighbour(lines, j, 1, lo, hi)) or { '', '' }
			if above == recv || below == recv {
				reported['group ${j}'] = true
				println('  line ${j + 1}: `${a.target}` (marked with `${a.marker}` at line ${a.line}) is written in a run of writes to `${recv}`: code that picks lines by the marker moves this line and leaves the lines written with it behind')
				found++
			}
		}
	}
	// Case 3: a line that tests for the marker together with another condition.
	for i, raw in lines {
		code := raw.trim_space()
		if old[code] || (!code.contains(' && ') && !code.contains(' || ')) {
			continue
		}
		for op in tested_operands(code) {
			if !is_marker(op, consts, module_text, appended) {
				continue
			}
			lo, hi := function_span(lines, i)
			if calls_with(lines[lo..hi + 1].join('\n'), strip_calls, op) {
				continue
			}
			println('  line ${i + 1}: lines are picked by marker `${op}` together with another condition, and this function does not remove it: a line that carries the marker and fails the other condition is written on with the marker in it')
			found++
			break
		}
	}
	if found > 0 {
		println('RESULT: ${found} place(s) where an in-band marker can reach output or be split from its group; run every reader on a marked line')
		exit(1)
	}
	println('RESULT: no in-band marker added')
}
