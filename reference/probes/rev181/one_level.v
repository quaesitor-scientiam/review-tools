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
	for n in 2 .. 3 {
		y := if n == 2 { mk(n) } else { fail() }
		println(y.a)
	}
	println('end')
}
