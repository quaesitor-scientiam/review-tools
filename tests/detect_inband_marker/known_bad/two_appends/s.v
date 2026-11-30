module m

const mark_a = '/* a */'
const mark_b = '/* b */'

fn a(s string) string {
	mut x := s
	x += ' ' + mark_a
	return x.all_before(mark_a)
}

fn b(s string) string {
	mut y := s
	y += ' ' + mark_b
	z := 'p' + 'q'
	return y + z
}
