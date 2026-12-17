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
		y := if n == 2 {
			mk(n)
		} else if n == 9 {
			fail()
		} else {
			continue
		}
		println(y.a)
	}
	println('end')
}
