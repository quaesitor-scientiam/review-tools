module mv

const moved_tag = '@@moved'

fn tag(line string) string {
	return line + ' ' + moved_tag
}
