module mv

import strings

fn take(lines []string) (string, string) {
	mut taken := strings.new_builder(0)
	mut kept := strings.new_builder(0)
	for line in lines {
		if line.ends_with(moved_tag) && !line.contains('.m"') {
			taken.writeln(line)
		} else {
			kept.writeln(line)
		}
	}
	return taken.str(), kept.str()
}
