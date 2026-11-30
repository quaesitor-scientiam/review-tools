module m

import strings

const sep = '//'

fn emit(mut sb strings.Builder, a string) {
	line := a + sep
	sb.writeln('{')
	sb.writeln(line)
	sb.writeln('}')
}
