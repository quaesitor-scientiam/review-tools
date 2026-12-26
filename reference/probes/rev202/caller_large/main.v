// trace: const size is 4 in main and 8 in m; Wrap[[size]int] holds main's [4]int: "h 1 2 3 4".
module main

import m

const size = 4

struct H {
	x i64
	w m.Wrap[[size]int]
	y i64 = 77
}

fn main() {
	arr := [1, 2, 3, 4]!
	h := H{
		w: arr
	}
	hw := h.w
	match hw {
		[size]int { println('h ${hw[0]} ${hw[1]} ${hw[2]} ${hw[3]}') }
		int {}
	}
}
