module mv

fn tag(line string) string {
	return line + ' ' + '@@moved'
}
