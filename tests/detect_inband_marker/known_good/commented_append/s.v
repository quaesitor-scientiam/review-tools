module m

import strings

fn emit(mut sb strings.Builder, item string) {
	mut line := item
	// line += ' /* old */'
	sb.writeln('{')
	sb.writeln(line)
	sb.writeln('}')
}
