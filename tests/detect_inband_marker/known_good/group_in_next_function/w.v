module m

import strings

const mark = '/* m */'

fn tag(item string) string {
	line := item + ' ' + mark
	return line.all_before(mark)
}

fn emit(mut sb strings.Builder, line string) {
	sb.writeln('{')
	sb.writeln(line)
	sb.writeln('}')
}
