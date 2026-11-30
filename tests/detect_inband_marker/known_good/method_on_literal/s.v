module m

fn tag(stmt string) string {
	mut s := stmt
	s += '// keep'.trim_space()
	return s
}
