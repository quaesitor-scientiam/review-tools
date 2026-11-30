module m

import strings

const mark = '/* m */'

fn emit(mut sb strings.Builder, item string) int {
	line := item + ' ' + mark
	sb.write_string('{')
	sb.write_string(line)
	return 0
}

fn strip(s string) string {
	return s.all_before(mark)
}
