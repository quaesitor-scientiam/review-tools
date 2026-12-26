// trace: H{} leaves r at the zero value of its first variant [2]Row: six zeros, after dirty()
//        has left 12345+i on the stack.
module main

type Row = [3]int
type Su = [2]Row | int

struct H {
	pad  int = 1
	r    Su
	tail int = 77
}

fn dirty() int {
	mut a := [40]int{}
	for i in 0 .. 40 {
		a[i] = 12345 + i
	}
	return a[39]
}

fn make() H {
	return H{}
}

fn main() {
	if dirty() == 0 {
		return
	}
	h := make()
	r := h.r
	match r {
		[2]Row {
			x := r
			for row in x {
				for v in row {
					print('${v} ')
				}
			}
			println('')
		}
		int {}
	}
}
