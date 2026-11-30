module m

import strings

const mark = '/* m */'

fn emit(mut sb strings.Builder, item string) int {
	line := item + ' ' + mark
	x := 1
	sb.writeln(line)
	return x
}

fn strip(s string) string {
	return s.all_before(mark)
}
