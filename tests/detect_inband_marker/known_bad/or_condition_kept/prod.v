module mv

const moved_tag = '@@moved'

fn tag(line string) string {
	x := line + ' ' + moved_tag
	y := x + 'z'
	return y
}
