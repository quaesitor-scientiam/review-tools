module a

import strings

const keep_tag = '/* keep */'

fn mark(line string) string {
	mut s := line
	s += ' ' + keep_tag
	return s
}

fn take(lines []string) string {
	mut out := strings.new_builder(0)
	for line in lines {
		if line.ends_with(keep_tag) && line.len > 3 {
			out.writeln(line.all_before(keep_tag).trim_space())
		} else {
			out.writeln(line.all_before(keep_tag).trim_space())
		}
	}
	return out.str()
}
