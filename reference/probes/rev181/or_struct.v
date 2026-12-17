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

fn opt(b bool) ?Ss {
	if b {
		return Ss{7}
	}
	return none
}

fn f(a bool) Ss {
	x := opt(false) or { if a { fail() } else { return Ss{5} } }
	return x
}

fn main() {
	println(f(false).a)
}
