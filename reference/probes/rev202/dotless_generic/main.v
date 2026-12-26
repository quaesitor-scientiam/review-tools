// trace: main-module generic sum Gen[int], first variant [2]Row with Row = [2]i64: four zeros.
module main

type Row = [2]i64
type Gen[T] = [2]Row | T

struct Hold {
	s Gen[int]
}

fn main() {
	h := Hold{}
	s := h.s
	if s is [2]Row {
		x := s[0]
		y := s[1]
		println('${x[0]} ${x[1]} ${y[0]} ${y[1]}')
	}
}
