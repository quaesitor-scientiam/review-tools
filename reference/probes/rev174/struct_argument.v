module main

struct Foo {
	num int
}

fn ident[T](x T) T {
	return x
}

fn word() string {
	return 'w'
}

fn inc(x int) int {
	return x + 1
}

fn main() {
	z := ident(Foo{num: 2})
	println(ident(z).num)
}
