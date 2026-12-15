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
	for z := 0; z < inc(
		1
	); z++ {
		println(ident(z))
	}
	z := word()
	println(ident(z))
}
