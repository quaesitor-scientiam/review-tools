module w

import strings

const gen_mark = '/* generated */'

fn emit(mut sb strings.Builder, item string) {
	line := item + ' ' + gen_mark
	sb.writeln('{')
	sb.writeln(line)
	sb.writeln('}')
}

fn strip(s string) string {
	return s.all_before(gen_mark)
}
