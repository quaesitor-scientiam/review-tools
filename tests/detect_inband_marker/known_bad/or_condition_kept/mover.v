module mv

import strings

fn take(lines []string) string {
	mut taken := strings.new_builder(0)
	for line in lines {
		if lines.len > 0 && taken.len >= 0 {
			taken.write_string('')
		}
		if line.ends_with('#if') || line.contains(moved_tag) {
			taken.writeln(line)
		}
	}
	return taken.str()
}
