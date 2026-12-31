// trace: x holds 4 bytes; in each function a is x[..2] and b is x[2..], so each call prints 2 2
// controls: one_statement must have no clone of b under -ownership; split must have one
module main

fn one_statement(x []u8) {
	a, b := x[..2], x[2..]
	println('one_statement ${a.len} ${b.len}')
}

fn split(x []u8) {
	a := unsafe { x[..2] }
	b := x[2..]
	println('split ${a.len} ${b.len}')
}

fn one_statement_fixed(x []u8) {
	a, b := unsafe { x[..2] }, x[2..]
	println('one_statement_fixed ${a.len} ${b.len}')
}

fn main() {
	one_statement([u8(1), 2, 3, 4])
	split([u8(1), 2, 3, 4])
	one_statement_fixed([u8(1), 2, 3, 4])
}
