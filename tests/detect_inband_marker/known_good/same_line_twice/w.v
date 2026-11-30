module m

import strings

const mark = '/* m */'

fn emit(mut sb strings.Builder, item string) int {
	line := item + ' ' + mark
	mut n := 0
	n += line.len
	n += line.len
	return n
}

fn strip(s string) string {
	return s.all_before(mark)
}
