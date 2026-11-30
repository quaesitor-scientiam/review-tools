module m

fn tag(stmt string) string {
	mut s := stmt
	s += r'// gen'
	return s
}
