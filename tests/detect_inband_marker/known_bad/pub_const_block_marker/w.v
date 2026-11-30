module m

import strings

pub const (
	first = 'plain'
	mark  = '/* m */'
)

fn emit(mut sb strings.Builder, item string) {
	line := item + ' ' + mark
	sb.writeln('{')
	sb.writeln(line)
	sb.writeln('}')
}

fn strip(s string) string {
	return s.all_before(mark)
}
