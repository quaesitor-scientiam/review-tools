module m

const mark = '/* m */'
const head = 'a' + mark

fn strip(s string) string {
	return s.all_before(mark)
}
