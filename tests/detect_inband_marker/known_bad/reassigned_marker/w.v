module m

import strings

const mark_m = '/* m */'

fn emit(mut sb strings.Builder, item string) {
	mut line := item
	line = item + ' ' + mark_m
	sb.writeln('{')
	sb.writeln(line)
	sb.writeln('}')
}

fn strip(s string) string {
	return s.all_before(mark_m)
}
