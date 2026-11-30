module m

fn tag(el string) string {
	mut s := el
	s += '<!-- gen -->'
	return s
}
