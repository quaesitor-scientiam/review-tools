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
	p := &Ss{4}
	q := if p.a == 4 { p } else { fail() }
	println(q.a)
}
