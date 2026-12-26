// trace: main-module sum, first variant [2]Row with Row = [3]i64; the zero value is six zeros.
module main

type Row = [3]i64
type Sm = [2]Row | int

struct Hold {
	s Sm
}

fn main() {
	h := Hold{}
	s := h.s
	if s is [2]Row {
		x := s[0]
		y := s[1]
		println('${x[0]} ${x[1]} ${x[2]} ${y[0]} ${y[1]} ${y[2]}')
	}
}
