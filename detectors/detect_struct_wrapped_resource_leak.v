// detect_struct_wrapped_resource_leak — V port of
// skills/code-review/detect_struct_wrapped_resource_leak.sh.
//
// One-hop struct-wrapped resource leak check. For every struct field whose type matches
// the resource regex (default `ecdsa\.(PrivateKey|PublicKey)`):
//   1. take the enclosing struct (the last `struct Name {` header at or above the field),
//   2. find every fn whose parenthesised return tuple mentions that struct and note the
//      tuple position,
//   3. for every call site `fn_name(` (same file; or the callers graphify reports when
//      GRAPHIFY_EXE and GRAPHIFY_GRAPH are set) whose `:=` LHS binds that position to
//      `_` (DISCARDED) or to a name without a matching `<name>.<field>.free()` anywhere
//      in the scanned file (LEAKED), report it.
//
// Usage: detect_struct_wrapped_resource_leak <file> [resource_type_regex] [gitrev]
//   The second argument is the resource regex unless it names an existing path (a file or a
//   folder, relative to the current folder). The batch (run_detectors) passes every detector
//   a base copy there, or an empty argument when there is none; both select the default
//   regex. The .sh original read the base copy as the regex
//   and found nothing through the runner. The known_bad case with_base_copy_in_second_slot
//   and the known_good case regex_in_second_slot hold both sides of the port's fix. A regex the
//   matcher cannot parse (a parenthesis or bracket left open, or a `)` with no `(`) is a usage error:
//   it is named and the exit is 2, not "nothing to check" (known_bad regex_*).
//
// A generic function, `fn f[T](...)` or `fn (r R) f[T](...)`, is checked like any other, and a
// call that names its type arguments, `f[int](...)`, is one of its call sites. A generic struct,
// `struct Holder[T, U] {`, is a struct header like any other, and its instances in a return
// tuple, `(Pair[A, B], Holder[int])`, are one return value each: the tuple is split only at
// commas outside `[...]`.
//
// Graphify integration IS ported: with GRAPHIFY_EXE and GRAPHIFY_GRAPH set it runs
// `<exe> explain <path>:<line> --graph <graph>` for the one declaration (path relative to
// GRAPHIFY_REPO_ROOT, default: current directory; when that is unset or empty and the current
// directory cannot be read, it says graphify is not used and scans the file alone), skips
// graphify's `note: ` lines, checks
// that the answer is about that function at that file and line, reads its first `called by`
// line entry by entry (`name (path:line)`, tags, ` at line N` or ` at lines N, M`, a build
// tag; the path ends at the first `:line)` and its parentheses balance) and scans those files
// under GRAPHIFY_REPO_ROOT. In each it checks only the call-site lines graphify lists for the
// file, so a same-named function or method called elsewhere in that file is not scanned. A
// file with an entry that lists no line, or whose listed line holds no `fn_name(` (a graph
// older than the file), is scanned whole by name, with a notice; a listed file that is not on
// disk or cannot be read is named in a notice and not scanned. graphify lists at most 40
// callers and then `… (+N more)`; the detector prints that N callers were not scanned. When it
// cannot use the answer (the file is outside the root, graphify fails, answers about another
// declaration, for one at another line of a graph older than the file, or prints no `called by`
// line or one it cannot read) it prints why and scans the file alone. Two known ways to land
// there: graphify also matches a file whose path ends in `/<path>`, so another file with a
// declaration on the same line can be answered about instead; and the root is compared as
// spelled after os.real_path, which keeps the case of a WSL path under /mnt as typed.
// Every file is split into lines as V counts them, at `\n` only (source_lines), so a lone `\r`
// does not move its lines away from graphify's numbers.
// tests/leak_graph/run.vsh holds the cases.
//
// Regex notes: the field line is matched as ident, blanks, <regex>, blanks. V's `regex`
// module returned no match for nested groups like the default pattern on this compiler
// (`(a\.(B|C))` never matched), so the port carries a tiny ERE-subset matcher instead:
// literals, `\x` escapes (\s \w \d classes), `.`, `[...]` classes (ranges, ^), `(...)`
// groups, `|`, and the `* + ?` quantifiers. Anything outside that subset (e.g. `{n,m}`,
// anchors, back-references) is treated as literal text; the match must cover the whole
// remainder of the line (the .sh pastes the regex raw between `\s+` and `\s*$`).
//
// Exit: 1 = a call site discards or never frees the wrapped resource, 0 = otherwise,
// 2 = unreadable file / usage error.
module main

import os

const default_re = r'ecdsa\.(PrivateKey|PublicKey)'

fn is_ws(c u8) bool {
	return c == ` ` || (c >= 9 && c <= 13)
}

fn is_word(c u8) bool {
	return c == `_` || (c >= `a` && c <= `z`) || (c >= `A` && c <= `Z`) || (c >= `0` && c <= `9`)
}

fn is_ident_start(c u8) bool {
	return c == `_` || (c >= `a` && c <= `z`) || (c >= `A` && c <= `Z`)
}

fn skip_ws(s string, from int) int {
	mut i := from
	for i < s.len && is_ws(s[i]) {
		i++
	}
	return i
}

fn skip_word(s string, from int) int {
	mut i := from
	for i < s.len && is_word(s[i]) {
		i++
	}
	return i
}

// field_decl parses `^\sps.ident\s+<resource>\s*$` and returns the field name.
fn field_decl(l string, re [][]Node) ?string {
	mut i := skip_ws(l, 0)
	if i >= l.len || !is_ident_start(l[i]) {
		return none
	}
	e := skip_word(l, i)
	name := l[i..e]
	i = skip_ws(l, e)
	if i == e {
		return none
	}
	rest := l[i..].trim_right(' \t\n\v\f\r')
	if rest == '' {
		return none
	}
	if match_alts(re, rest, 0, fn [rest] (e int) bool {
		return e == rest.len
	})
	{
		return name
	}
	return none
}

// Node is one element of the ERE-subset AST: kind 0 literal byte, 1 any, 2 class,
// 3 group (alts); min/max are the quantifier bounds.
struct Node {
	kind  int
	ch    u8
	items []ClassItem
	neg   bool
	alts  [][]Node
	min   int
	max   int
}

struct ClassItem {
	lo u8
	hi u8
}

fn class_for_escape(c u8) ?([]ClassItem, bool) {
	match c {
		`s` {
			return [ClassItem{` `, ` `}, ClassItem{9, 13}], false
		}
		`S` {
			return [ClassItem{` `, ` `}, ClassItem{9, 13}], true
		}
		`w` {
			return [ClassItem{`a`, `z`}, ClassItem{`A`, `Z`}, ClassItem{`0`, `9`}, ClassItem{`_`, `_`}], false
		}
		`d` {
			return [ClassItem{`0`, `9`}], false
		}
		else {
			return none
		}
	}
}

struct Parser {
	p string
mut:
	i int
}

// parse_alts parses `seq ( '|' seq )*` until ')' or the end. ok=false on a syntax error.
fn (mut ps Parser) parse_alts(depth int) ([][]Node, bool) {
	mut alts := [][]Node{}
	mut seq := []Node{}
	for ps.i < ps.p.len {
		c := ps.p[ps.i]
		if c == `)` {
			if depth == 0 {
				return alts, false
			}
			break
		}
		if c == `|` {
			alts << seq
			seq = []Node{}
			ps.i++
			continue
		}
		mut n := Node{
			min: 1
			max: 1
		}
		if c == `(` {
			ps.i++
			sub, ok := ps.parse_alts(depth + 1)
			if !ok || ps.i >= ps.p.len || ps.p[ps.i] != `)` {
				return alts, false
			}
			ps.i++
			n = Node{
				kind: 3
				alts: sub
				min:  1
				max:  1
			}
		} else if c == `[` {
			ps.i++
			mut neg := false
			if ps.i < ps.p.len && ps.p[ps.i] == `^` {
				neg = true
				ps.i++
			}
			mut items := []ClassItem{}
			mut first := true
			for ps.i < ps.p.len && (ps.p[ps.i] != `]` || first) {
				first = false
				mut lo := ps.p[ps.i]
				ps.i++
				if lo == `\\` && ps.i < ps.p.len {
					lo = ps.p[ps.i]
					ps.i++
				}
				if ps.i + 1 < ps.p.len && ps.p[ps.i] == `-` && ps.p[ps.i + 1] != `]` {
					items << ClassItem{lo, ps.p[ps.i + 1]}
					ps.i += 2
				} else {
					items << ClassItem{lo, lo}
				}
			}
			if ps.i >= ps.p.len {
				return alts, false
			}
			ps.i++
			n = Node{
				kind:  2
				items: items
				neg:   neg
				min:   1
				max:   1
			}
		} else if c == `.` {
			ps.i++
			n = Node{
				kind: 1
				min:  1
				max:  1
			}
		} else if c == `\\` && ps.i + 1 < ps.p.len {
			e := ps.p[ps.i + 1]
			ps.i += 2
			if items, neg := class_for_escape(e) {
				n = Node{
					kind:  2
					items: items
					neg:   neg
					min:   1
					max:   1
				}
			} else {
				n = Node{
					ch:  e
					min: 1
					max: 1
				}
			}
		} else {
			ps.i++
			n = Node{
				ch:  c
				min: 1
				max: 1
			}
		}
		if ps.i < ps.p.len {
			q := ps.p[ps.i]
			if q == `*` {
				n = Node{
					...n
					min: 0
					max: 1000000
				}
				ps.i++
			} else if q == `+` {
				n = Node{
					...n
					max: 1000000
				}
				ps.i++
			} else if q == `?` {
				n = Node{
					...n
					min: 0
				}
				ps.i++
			}
		}
		seq << n
	}
	alts << seq
	return alts, true
}

fn parse_ere(src string) ?[][]Node {
	mut ps := Parser{
		p: src
	}
	alts, ok := ps.parse_alts(0)
	if !ok || ps.i != src.len {
		return none
	}
	return alts
}

fn match_one(n Node, s string, si int, k fn (int) bool) bool {
	match n.kind {
		0 {
			return si < s.len && s[si] == n.ch && k(si + 1)
		}
		1 {
			return si < s.len && k(si + 1)
		}
		2 {
			if si >= s.len {
				return false
			}
			mut hit := false
			for it in n.items {
				if s[si] >= it.lo && s[si] <= it.hi {
					hit = true
					break
				}
			}
			return hit != n.neg && k(si + 1)
		}
		else {
			return match_alts(n.alts, s, si, k)
		}
	}
}

fn match_rep(n Node, count int, s string, si int, k fn (int) bool) bool {
	if count < n.max {
		if match_one(n, s, si, fn [n, count, s, si, k] (e int) bool {
			if e == si && count >= n.min {
				return false
			}
			return match_rep(n, count + 1, s, e, k)
		})
		{
			return true
		}
	}
	return count >= n.min && k(si)
}

fn match_seq(seq []Node, ni int, s string, si int, k fn (int) bool) bool {
	if ni == seq.len {
		return k(si)
	}
	return match_rep(seq[ni], 0, s, si, fn [seq, ni, s, k] (e int) bool {
		return match_seq(seq, ni + 1, s, e, k)
	})
}

fn match_alts(alts [][]Node, s string, si int, k fn (int) bool) bool {
	for seq in alts {
		if match_seq(seq, 0, s, si, k) {
			return true
		}
	}
	return false
}

// struct_header returns the name of `^\s*(pub\s+)?(mut:\s*)?struct\s+Name(\[...\])?\s*{`. The
// `[...]` holds a generic struct's type parameters, `struct Holder[T, U] {`; its brackets must
// balance (type_args_end), or the line is no header.
fn struct_header(l string) ?string {
	mut i := skip_ws(l, 0)
	if l[i..].starts_with('pub') {
		j := skip_ws(l, i + 3)
		if j > i + 3 {
			i = j
		}
	}
	if l[i..].starts_with('mut:') {
		i = skip_ws(l, i + 4)
	}
	if !l[i..].starts_with('struct') {
		return none
	}
	j := skip_ws(l, i + 6)
	if j == i + 6 || j >= l.len || !is_ident_start(l[j]) {
		return none
	}
	e := skip_word(l, j)
	p := type_args_end(l, e)
	if p < 0 {
		return none
	}
	k := skip_ws(l, p)
	if k < l.len && l[k] == `{` {
		return l[j..e]
	}
	return none
}

// fn_name parses `^\s*(pub\s+)?fn\s+(\([^)]*\)\s+)?ident(\[...\])?(` and returns ident, or ''
// when the line is no such line. The `[...]` holds a generic function's type parameters; its
// brackets must balance (type_args_end).
fn fn_name(l string) string {
	mut i := skip_ws(l, 0)
	if l[i..].starts_with('pub') {
		j := skip_ws(l, i + 3)
		if j > i + 3 {
			i = j
		}
	}
	if !l[i..].starts_with('fn') || i + 2 >= l.len || !is_ws(l[i + 2]) {
		return ''
	}
	i = skip_ws(l, i + 2)
	if i < l.len && l[i] == `(` {
		close := l.index_after(')', i) or { return '' }
		j := skip_ws(l, close + 1)
		if j == close + 1 {
			return ''
		}
		i = j
	}
	if i >= l.len || !is_ident_start(l[i]) {
		return ''
	}
	e := skip_word(l, i)
	// A generic function's type parameters, `fn f[T, U](`, come between the name and `(`.
	p := type_args_end(l, e)
	if p >= 0 && p < l.len && l[p] == `(` {
		return l[i..e]
	}
	return ''
}

// type_args_end returns the index just after the `[...]` that starts at `i` in `l`, whose
// brackets must balance (`[map[string]int]`), or `i` itself when `l[i]` is no `[` or `i` is the
// end of `l`; -1 when that `[` is never closed. It reads the type parameters of a generic
// function, `fn f[T](`, and the type arguments of a call, `f[int](`.
fn type_args_end(l string, i int) int {
	if i >= l.len || l[i] != `[` {
		return i
	}
	mut depth := 0
	for k := i; k < l.len; k++ {
		if l[k] == `[` {
			depth++
		} else if l[k] == `]` {
			depth--
			if depth == 0 {
				return k + 1
			}
		}
	}
	return -1
}

// has_call reports whether `l` holds `call` with no letter, digit or `_` just before it, so
// that `hh.key.free()` is no free of `h.key`. The space put in front stands for the start of
// the line.
fn has_call(l string, call string) bool {
	s := ' ' + l
	mut from := 0
	for {
		j := s.index_after(call, from) or { return false }
		if !is_word(s[j - 1]) {
			return true
		}
		from = j + 1
	}
	return false
}

// return_tuple extracts the capture of `.*\)\s*!?\(([^{]*)\)\s*\{?\s*$` (greedy `.*`).
fn return_tuple(l string) string {
	mut s := l.trim_right(' \t\n\v\f\r')
	if s.ends_with('{') {
		s = s[..s.len - 1].trim_right(' \t\n\v\f\r')
	}
	if !s.ends_with(')') {
		return ''
	}
	t := s[..s.len - 1]
	for k := t.len - 1; k >= 0; k-- {
		if t[k] != `(` {
			continue
		}
		if t[k + 1..].contains('{') {
			return ''
		}
		mut j := k - 1
		if j >= 0 && t[j] == `!` {
			j--
		}
		for j >= 0 && is_ws(t[j]) {
			j--
		}
		if j >= 0 && t[j] == `)` {
			return t[k + 1..]
		}
	}
	return ''
}

// split_tuple splits a return tuple at the commas outside `[...]`, so the type arguments of
// `Pair[A, B]` stay in one part and the parts are the return values. A `]` with no `[` before it
// is read as text. '' gives [''], as `split(',')` does.
fn split_tuple(s string) []string {
	mut out := []string{}
	mut depth := 0
	mut from := 0
	for k := 0; k < s.len; k++ {
		if s[k] == `[` {
			depth++
		} else if s[k] == `]` && depth > 0 {
			depth--
		} else if s[k] == `,` && depth == 0 {
			out << s[from..k]
			from = k + 1
		}
	}
	out << s[from..]
	return out
}

// has_word_bounded reports whether s contains name with \b on both sides.
fn has_word_bounded(s string, name string) bool {
	mut start := 0
	for {
		idx := s.index_after(name, start) or { return false }
		start = idx + 1
		if idx > 0 && is_word(s[idx - 1]) {
			continue
		}
		e := idx + name.len
		if e < s.len && is_word(s[e]) {
			continue
		}
		return true
	}
	return false
}

// call_sites returns (1-based line, line) for lines containing `\bname\(`, or `\bname[...](`, a
// call that names its type arguments (`name[int](`, `name[map[string]int](`). An index into an
// array of functions with the same name, `name[0](`, reads as a call too.
fn call_sites(lines []string, name string) [][]string {
	mut out := [][]string{}
	for i, l in lines {
		mut start := 0
		for {
			idx := l.index_after(name, start) or { break }
			start = idx + 1
			if idx > 0 && is_word(l[idx - 1]) {
				continue
			}
			// A longer name, `name2(`, has a word byte here, which is neither `[` nor `(`.
			p := type_args_end(l, idx + name.len)
			if p < 0 || p >= l.len || l[p] != `(` {
				continue
			}
			out << ['${i + 1}', l]
			break
		}
	}
	return out
}

// lhs_of parses the `:=` LHS the way the shell's sed does; '' when the line is not a
// definition with a plain-identifier LHS list.
fn lhs_of(l string) string {
	c := l.index(':') or { return '' }
	if c + 1 >= l.len || l[c + 1] != `=` {
		return ''
	}
	mut p := l[..c]
	mut i := skip_ws(p, 0)
	if p[i..].starts_with('mut') {
		j := skip_ws(p, i + 3)
		if j > i + 3 && j < p.len && is_ident_start(p[j]) {
			i = j
		}
	}
	p = p[i..]
	if p == '' {
		return ''
	}
	for n, part in p.split(',') {
		t := if n == 0 { part } else { part.trim_left(' \t\n\v\f\r') }
		if t == '' || !is_ident_start(t[0]) {
			return ''
		}
		for ch in t {
			if !is_word(ch) && !is_ws(ch) {
				return ''
			}
		}
	}
	return p
}

// strip_mut removes `^\s*(mut\s+)?` and trailing blanks.
fn strip_mut(raw string) string {
	mut s := raw.trim_left(' \t\n\v\f\r')
	if s.starts_with('mut') {
		j := skip_ws(s, 3)
		if j > 3 {
			s = s[j..]
		}
	}
	return s.trim_right(' \t\n\v\f\r')
}

// source_lines splits the text of a V file into lines as V's parser, and so graphify, counts
// them: a line ends only at `\n`. The `\r`s at the end of a line are removed, so a CRLF file reads
// as an LF one; a lone `\r` elsewhere stays in its line, where is_ws counts it as blank. The empty
// piece after a final `\n` is no line, and empty text has none. os.read_lines and
// split_into_lines also end a line at a lone `\r`, which puts every later line one past the
// line graphify gives for it.
fn source_lines(text string) []string {
	mut lines := text.split('\n')
	if lines.last() == '' {
		lines.delete_last()
	}
	return lines.map(it.trim_right('\r'))
}

// graph_selector returns `path:line`, which names to `graphify explain` the one declaration at
// `line` of `file`: the path relative to `repo_root`, with `/`. graphify matches no absolute
// path and no `\`. It returns an error saying why when `file` is not inside `repo_root`.
fn graph_selector(file string, repo_root string, line int) !string {
	full := os.real_path(file).replace('\\', '/')
	prefix := os.real_path(repo_root).replace('\\', '/').trim_right('/') + '/'
	// real_path gives an existing path its case on disk on Windows (`s:\REPO` -> `S:\repo`).
	if !full.starts_with(prefix) {
		return error('${file} is not inside GRAPHIFY_REPO_ROOT ${repo_root}')
	}
	return '${full[prefix.len..]}:${line}'
}

// GraphCallers is what the `called by` line of `graphify explain` says about one declaration.
struct GraphCallers {
	paths   []string         // caller files, sorted, each once
	lines   map[string][]int // per file, the call-site lines graphify lists, as listed
	no_line map[string]bool  // files with an entry that lists no call-site line
	more    int              // callers graphify left out: `… (+N more)`; 0 when not cut
}

// leading_digits returns the digits `s` starts with, '' when it starts with none.
fn leading_digits(s string) string {
	mut e := 0
	for e < s.len && s[e] >= `0` && s[e] <= `9` {
		e++
	}
	return s[..e]
}

// balanced reports whether every `)` in `s` closes an earlier `(` and every `(` is closed.
fn balanced(s string) bool {
	mut depth := 0
	for c in s {
		if c == `(` {
			depth++
		} else if c == `)` {
			depth--
			if depth < 0 {
				return false
			}
		}
	}
	// depth never goes below 0 here, so `< 1` is `== 0`.
	return depth < 1
}

// CallerEntry is one entry of graphify's `called by` list: a caller's file and the lines of its
// calls there (none when graphify lists none).
struct CallerEntry {
	path  string
	lines []int
}

// read_entry reads the caller entry `s` starts with, as graph_ops.v prints it (`label`,
// `CallList.items`, `at_lines`): `name (path:line)`, tags such as ` [inferred]`, ` at line N` or
// ` at lines N, M`, then a build tag ` [$if cond]`. Each part after `)` may be missing. The path
// ends at the first `:digits)` after ` (`, and its parentheses must balance. It returns the
// entry and the text after it, or an error saying what is not there.
fn read_entry(s string) !(CallerEntry, string) {
	open := s.index(' (') or { return error('no `name (path:line)`') }
	mut from := open + 2
	mut colon := -1
	for {
		c := s.index_after(':', from) or { return error('no `:line)` after `(`') }
		num := leading_digits(s[c + 1..])
		if num != '' && s[c + 1 + num.len..].starts_with(')') {
			colon = c
			break
		}
		from = c + 1
	}
	path := s[open + 2..colon]
	if path == '' || !balanced(path) {
		return error('no path in `(${path}:line)`')
	}
	mut rest := s[colon + 1 + leading_digits(s[colon + 1..]).len + 1..]
	for rest.starts_with(' [') && !rest.starts_with(' [\$if ') {
		close := rest.index(']') or { return error('a tag with no `]`') }
		rest = rest[close + 1..]
	}
	mut lines := []int{}
	mut at := ''
	if rest.starts_with(' at lines ') {
		at = ' at lines '
	} else if rest.starts_with(' at line ') {
		at = ' at line '
	}
	if at != '' {
		rest = rest[at.len..]
		for {
			num := leading_digits(rest)
			if num == '' {
				return error('no number after `at line`')
			}
			lines << num.int()
			rest = rest[num.len..]
			// The next number follows `, `; so does the next entry, which starts with no digit.
			if !(rest.starts_with(', ') && leading_digits(rest[2..]) != '') {
				break
			}
			rest = rest[2..]
		}
	}
	if rest.starts_with(' [\$if ') {
		close := rest.index(']') or { return error('a build tag with no `]`') }
		rest = rest[close + 1..]
	}
	return CallerEntry{path, lines}, rest
}

// graphify_callers returns the callers of the declaration `selector` names, from the first
// `called by` line of `graphify explain`: their files, the call-site lines in each, and how
// many callers graphify cut from the list. It returns an error saying why the answer cannot
// be used: graphify failed, the answer is about another declaration than `func_name` at the
// selector's file and line, or its `called by` line is missing or cannot be read. Asked by
// bare name, graphify prints a block for each of a few declarations of that name, whose
// callers were merged, or only a list for many.
fn graphify_callers(exe string, graph string, selector string, func_name string) !GraphCallers {
	res := os.exec([exe, 'explain', selector, '--graph', graph])
	// os.exec merges stderr into the output, where graphify puts each `note: ...` (a graph that
	// may be out of date, a worktree extracted again) on a line of its own before the answer.
	lines := res.output.replace('\r', '').split('\n').filter(it.trim_space() != ''
		&& !it.starts_with('note: '))
	first := lines[0] or { '' }
	if res.exit_code != 0 {
		return error('graphify explain ${selector} exited ${res.exit_code}: ${first}')
	}
	want_path := selector.all_before_last(':')
	want_line := selector.all_after_last(':')
	h_name := first.all_after(' ').all_before('  (')
	h_at := first.all_after('  (').all_before(')')
	if !(first.starts_with('fn ') || first.starts_with('method ')) || h_name != func_name
		|| h_at.all_before_last(':') != want_path || h_at.all_after_last(':') != want_line {
		return error('graphify explain ${selector} answered about `${first}`, not ${func_name} at ${selector}')
	}
	// Only the first `called by` line: any later one belongs to another declaration's block.
	l := lines.filter(it.starts_with('called by'))[0] or {
		return error('graphify prints no `called by` line for ${func_name} at ${selector}')
	}
	mut lines_of := map[string][]int{}
	mut no_line := map[string]bool{}
	mut more := 0
	// graph_ops.v `capped`: the entries joined by `, `, and ` … (+N more)` after the 40th.
	mut s := l.all_after(':').trim_left(' ')
	for s != '' {
		entry, rest := read_entry(s) or {
			return error('graphify explain ${selector}: cannot read the `called by` line at `${s}`: ${err.msg()}')
		}
		// `<<` adds a missing key, also for an entry with no line.
		if entry.lines.len == 0 {
			no_line[entry.path] = true
		}
		lines_of[entry.path] << entry.lines
		if rest.starts_with(', ') {
			s = rest[2..]
			continue
		}
		if rest != '' {
			// `pre` ends in `+` and `post` starts with ` `, so the two cannot overlap.
			pre, post := ' … (+', ' more)'
			cut := if rest.starts_with(pre) && rest.ends_with(post) {
				rest[pre.len..rest.len - post.len]
			} else {
				''
			}
			if cut == '' || leading_digits(cut) != cut {
				return error('graphify explain ${selector}: cannot read the `called by` line at `${rest}`')
			}
			more = cut.int()
		}
		break
	}
	mut keys := lines_of.keys()
	keys.sort()
	return GraphCallers{
		paths:   keys
		lines:   lines_of
		no_line: no_line
		more:    more
	}
}

// graph_sites returns the call sites to check in a caller file `slines`: those of `func_name`
// on the lines graphify lists for it, in file order, each once. It returns all of the file's
// sites by name instead, with the reason, when graphify lists no line for an entry of this file
// or a listed line holds no call of `func_name` (a graph older than the file).
fn graph_sites(slines []string, func_name string, listed []int, no_line bool) ([][]string, string) {
	all := call_sites(slines, func_name)
	if no_line {
		return all, 'graphify gives no call-site line'
	}
	out := all.filter(it[0].int() in listed)
	for n in listed {
		if !out.any(it[0].int() == n) {
			return all, 'line ${n} holds no call of ${func_name}'
		}
	}
	return out, ''
}

// graph_callers_of returns the callers graphify knows for the function declared at `line` of
// `file`, or an error saying why the graph cannot answer for it; the caller then scans `file`
// alone.
fn graph_callers_of(exe string, graph string, file string, repo_root string, line int, func_name string) !GraphCallers {
	selector := graph_selector(file, repo_root, line)!
	return graphify_callers(exe, graph, selector, func_name)
}

fn main() {
	if os.args.len < 2 {
		eprintln('usage: detect_struct_wrapped_resource_leak <file> [resource_type_regex] [gitrev]')
		exit(2)
	}
	file := os.args[1]
	// $2 is a resource-type regex ONLY when it is not a path: run_detectors
	// passes the base-revision copy there, and the shell original silently used
	// that path as the regex and found nothing (see tests/DETECTOR_NOTES.md).
	resource_re := if os.args.len > 2 && os.args[2] != '' && !os.exists(os.args[2]) {
		os.args[2]
	} else {
		default_re
	}
	lines := source_lines(os.read_file(file) or {
		println('cannot read ${file}')
		exit(2)
	})
	println('=== struct-wrapped resource leak detector: ${file} (resource: ${resource_re}) ===')
	graphify_exe := os.getenv('GRAPHIFY_EXE')
	graphify_graph := os.getenv('GRAPHIFY_GRAPH')
	mut repo_root := os.getenv('GRAPHIFY_REPO_ROOT')
	if repo_root == '' {
		repo_root = os.getwd()
	}
	// parse_ere refuses only a `)` with no `(`, a `(` with no `)` and a `[` with no `]`; any other
	// text it reads as the subset or as literal bytes.
	re_opt := parse_ere(resource_re) or {
		println("cannot parse resource regex '${resource_re}': a ( or [ is not closed, or a ) has no (")
		exit(2)
	}
	mut found := false
	mut any_struct := false
	for fi, fl in lines {
		field_ln := fi + 1
		field_name := field_decl(fl, re_opt) or { continue }
		// Nearest struct header at or above the field (name is never reset).
		mut struct_name := ''
		for k := 0; k <= fi; k++ {
			if n := struct_header(lines[k]) {
				struct_name = n
			}
		}
		if struct_name == '' {
			continue
		}
		any_struct = true
		println('--- struct ${struct_name}.${field_name} (${resource_re}), declared line ${field_ln} ---')
		for si, sl in lines {
			sig_ln := si + 1
			func_name := fn_name(sl)
			if func_name == '' {
				continue
			}
			// No tuple gives [''], whose one part names no struct.
			mut parts := split_tuple(return_tuple(sl))
			// `(A, B,)`: the empty part after the last comma is no return value.
			if parts.last() == '' {
				parts.delete_last()
			}
			// The struct's index among the return values (the last one when it is named twice).
			mut struct_at := -1
			for pi, part in parts {
				if has_word_bounded(part, struct_name) {
					struct_at = pi
				}
			}
			if struct_at < 0 {
				continue
			}
			println('  fn ${func_name}(...) returns ${struct_name} at position ${struct_at + 1}/${parts.len}')

			mut scan_labels := [file]
			mut scan_lines := [lines]
			mut scan_sites := [call_sites(lines, func_name)]
			// os.exists('') is false, so an unset GRAPHIFY_EXE needs no test of its own.
			if graphify_graph != '' && os.exists(graphify_exe) {
				if repo_root == '' {
					println('  (graphify: not used for ${func_name}: GRAPHIFY_REPO_ROOT is unset or empty and the current folder cannot be read)')
				} else if callers := graph_callers_of(graphify_exe, graphify_graph, file,
					repo_root, sig_ln, func_name)
				{
					scan_labels = []string{}
					scan_lines = [][]string{}
					scan_sites = [][][]string{}
					for p in callers.paths {
						abs := repo_root + '/' + p
						if !os.is_file(abs) {
							println('  (graphify: ${p}: not on disk; not scanned)')
							continue
						}
						clines := source_lines(os.read_file(abs) or {
							println('  (graphify: ${p}: cannot be read: ${err.msg()}; not scanned)')
							continue
						})
						sites, why := graph_sites(clines, func_name, callers.lines[p] or {
							[]int{}
						}, p in callers.no_line)
						if why != '' {
							println('  (graphify: ${p}: ${why}; scanning the file by name)')
						}
						scan_labels << p
						scan_lines << clines
						scan_sites << sites
					}
					println('  (graphify: ${scan_labels.len} caller file(s) across the codebase, not just ${file})')
					if callers.more > 0 {
						println('  (graphify listed only some callers: ${callers.more} more not scanned)')
					}
				} else {
					println('  (graphify: not used for ${func_name}: ${err.msg()})')
				}
			}
			for idx, slines in scan_lines {
				label := scan_labels[idx]
				for site in scan_sites[idx] {
					call_ln := site[0].int()
					call_rest := site[1]
					if label == file && call_ln == sig_ln {
						continue
					}
					// A line that is no `a, b := ...` (a comment, a `return f()`) has no lhs:
					// [''] here, whose one part is empty.
					lparts := lhs_of(call_rest).split(',')
					if lparts.len <= struct_at {
						continue
					}
					// strip_mut leaves nothing of a part that is only `mut`.
					v := strip_mut(lparts[struct_at])
					if v == '' {
						continue
					}
					if v == '_' {
						println('    ${label}:${call_ln}: DISCARDED -> _ (call to ${func_name} discards its ${struct_name} return, dropping .${field_name})')
						found = true
						continue
					}
					if slines.any(has_call(it, '${v}.${field_name}.free()')) {
						println('    ${label}:${call_ln}: FREED     -> ${v}.${field_name}')
					} else {
						println('    ${label}:${call_ln}: LEAKED    -> ${v} (no `${v}.${field_name}.free()` anywhere in ${label})')
						found = true
					}
				}
			}
		}
	}
	if !any_struct {
		println("RESULT: no struct field of type matching '${resource_re}' found -- nothing to check.")
		exit(0)
	}
	if found {
		println('RESULT: a struct-wrapped resource is discarded or unfreed at some call site -- resource leak.')
		exit(1)
	}
	println('RESULT: every call site captures and frees the struct-wrapped resource.')
}
