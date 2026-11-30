module m

const mark = '/* m */'

fn emit(mut out []string, item string) {
	line := item + ' ' + mark
	out << '{'
	out << line
	out << '}'
}

fn strip(s string) string {
	return s.all_before(mark)
}
