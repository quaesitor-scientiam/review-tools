module m

import strings

const mark = '/* m */'

fn emit(mut sb strings.Builder, item string) int {
	line := item + ' ' + mark
	sb.writeln(line)
	sb.writeln('}')
	return 0
}

fn strip(s string) string {
	return s.all_before(mark)
}
