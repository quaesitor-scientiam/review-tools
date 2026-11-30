module m

fn tag(stmt string) string {
	mut s := stmt
	s += " /* gen */"
	return s
}
