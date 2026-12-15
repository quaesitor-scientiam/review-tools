// What V's scanner returns for a text, and which tokens it puts a `;` after at a line break.
// trace: toks('a\n') gives [.name, .semicolon]; the `;` is one no source byte spells
// controls: `a ; b` must show the written `;` as a line without (inserted); `+` before a line break must show none
module main

import v.pref
import v.scanner
import v.token

fn toks(src string) []string {
	p := pref.new_preferences()
	file := token.File.unindexed('p.v', src.len)
	mut s := scanner.new_scanner(p, .normal)
	s.init(file, src)
	mut out := []string{}
	for {
		t := s.scan()
		if t == .eof {
			break
		}
		written := s.pos < src.len && src[s.pos] == `;`
		out << if t == .semicolon && !written { ';(inserted)' } else { '${t}' }
	}
	return out
}

fn main() {
	println('control, written `;`: ${toks('a ; b +').join(' ')}')
	println('control, `+` before a line break: ${toks('a +\nb +').join(' ')}')
	mut after := []string{}
	mut none_after := []string{}
	for item in ['a', '1', '1.5', '"s"', '`c`', ')', ']', '}', '(', '[', '{', ',', '.', '+', '-',
		'*', '/', '%', '&', '|', '^', '~', '!', '?', '=', ':=', '+=', '==', '<', '>', '&&', '||',
		'<<', '>>', '++', '--', ':', '..', '...', '<-', '@FN', '$', '#', 'break', 'continue', 'return',
		'true', 'false', 'none', 'nil', 'if', 'else', 'for', 'in', 'is', 'as', 'or', 'fn', 'mut',
		'struct', 'unsafe', 'match', 'goto', 'typeof', 'sizeof', 'shared', 'lock', 'defer', 'go',
		'spawn', 'import', 'const', 'type', 'pub'] {
		// a second line, so that a `;` at the end of the text is not what is seen
		if toks(item + '\n+ +').any(it == ';(inserted)') {
			after << item
		} else {
			none_after << item
		}
	}
	println('`;` inserted at a line break after: ${after.join(' ')}')
	println('none after: ${none_after.join(' ')}')
	for label, header in {
		'header on one line':             'for z := 0; z < f(1); z++ {'
		'line break after an argument':   'for z := 0; z < f(\n1\n); z++ {'
		'line break after a comma only':  'for z := 0; z < f(1,\n2); z++ {'
		'line break after an operator':   'for z := 0; z <\n3; z++ {'
		'line break in the first clause': 'for z := f(\n1\n); z < 3; z++ {'
		'comment after an argument':      'for z := 0; z < f(1 // one\n); z++ {'
	} {
		n := toks(header).filter(it.contains(';') || it.contains('semicolon')).len
		println('${label}: ${n} `;` before the body')
	}
	for row in ['}\n*p = 1', '}\n(word()).len', '}\n.foo', '}\n[1, 2].len', '} *p = 1', '} (word()).len',
		'} .num', '} + 1'] {
		println('token after the brace in `${row.replace('\n', '\\n')}`: ${toks(row)[1]}')
	}
}
