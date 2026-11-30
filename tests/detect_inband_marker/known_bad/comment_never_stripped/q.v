module q

fn audit(stmt string) string {
	mut s := stmt
	s += ' -- v:audit'
	return s
}

const audit_tail = 'a' + ' -- v:tail'
