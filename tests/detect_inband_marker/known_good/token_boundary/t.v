module m

import strings

const mark = '/* m */'

fn emit(mut sb strings.Builder, base string, ac string, c2 string, c_ string, cc string) string {
	mut c := base
	c += ' ' + mark
	sb.writeln(ac)
	sb.writeln(c2)
	sb.writeln(c_)
	sb.writeln(cc)
	return c.all_before(mark)
}
