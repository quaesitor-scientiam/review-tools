module m

const mark = '/* m */'

fn strip(s string) string {
	return s.all_before(mark)
}

const tail = 'a' + mark
