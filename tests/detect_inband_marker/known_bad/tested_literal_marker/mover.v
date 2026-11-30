module mv

fn take(lines []string) []string {
	mut out := []string{}
	for line in lines {
		if line.ends_with('@@moved') && line.len > 2 {
			out << line
		}
	}
	return out
}
