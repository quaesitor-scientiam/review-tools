module m

import strings

const gen_mark = '/* gen */'

fn emit(mut sb strings.Builder) {
	line := gen_mark
	sb.writeln('{')
	sb.writeln(line)
	sb.writeln('}')
}
