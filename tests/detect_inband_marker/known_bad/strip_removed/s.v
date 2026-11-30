module m

const mark = '/* m */'

fn tag(s string) string {
	return s + ' ' + mark
}
