module m

import strings

const sep = ' and '
const sep_long = 'x'

fn join(mut sb strings.Builder, a string, b string) {
	line := a + sep + b
	if line.contains(sep_long) && line.contains('q') {
		sb.writeln('[')
		sb.writeln(line)
		sb.writeln(']')
	}
}
