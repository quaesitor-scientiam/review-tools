module m

import strings

const mark = '/* m */'

fn clean(s string) string {
	return s.all_before(mark)
}

const marked_ok = 'a'.contains(mark) && true

fn mark_it(s string) string {
	return s + ' ' + mark
}

fn take(mut sb strings.Builder, lines []string) {
	for line in lines {
		if line.ends_with(mark) && line.len > 3 {
			sb.writeln(line)
		}
	}
}
