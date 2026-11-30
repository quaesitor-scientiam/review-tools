module m

fn tag(stmt string) string {
	mut s := stmt
	s += c'/* gen */'
	return s
}
