module m

import strings

const mark = '/* m */'

fn mark_it(s string) string {
	return s + ' ' + mark
}

fn clean(s string) string {
	return s.all_before(mark)
}

pub fn take(mut sb strings.Builder, lines []string) {
	for line in lines {
		if line.ends_with(mark) && line.len > 3 {
			sb.writeln(line)
		}
	}
}
