module main

struct Ss {
	a int
}

@[noreturn]
fn fail() {
	exit(3)
}

fn mk(n int) Ss {
	return Ss{n}
}

fn main() {
	for n in 1 .. 4 {
		y := if n == 2 { mk(n) } else { nosuch }
		println(y.a)
	}
	println('end')
}
