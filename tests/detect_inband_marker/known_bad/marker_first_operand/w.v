module m

import strings

const mark = '/* m */'

fn emit(mut sb strings.Builder, item string) {
	line := mark + ' ' + item
	sb.writeln('{')
	sb.writeln(line)
	sb.writeln('}')
}

fn strip(s string) string {
	return s.all_before(mark)
}
