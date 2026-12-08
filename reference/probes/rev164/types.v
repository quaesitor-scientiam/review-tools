module main

// trace: x is u8 255; each line prints the checker's type of one expression.
// controls: x + 1 must print u8; u32(7) + -1 must print u32.
const one = 1

enum Color {
	red
	green
}

struct S {
	a u8
	b u32
}

fn main() {
	x := u8(255)
	println('x + 1: ${typeof(x + 1).name}')
	println('x + one: ${typeof(x + one).name}')
	println('x + (1): ${typeof(x + (1)).name}')
	println('u8(255) + -1: ${typeof(x + -1).name}')
	println('u16(3) + -1: ${typeof(u16(3) + -1).name}')
	println('u32(7) + -1: ${typeof(u32(7) + -1).name}')
	println('sizeof(u8): ${typeof(sizeof(u8)).name}')
	println('__offsetof(S, b): ${typeof(__offsetof(S, b)).name}')
	println('`a`: ${typeof(`a`).name}')
	println('Color.red: ${typeof(Color.red).name}')
	println('u16(1): ${typeof(u16(1)).name}')
	println('u8(255) + -1 (cast form): ${typeof(u8(255) + -1).name}')
	println('x + 255: ${typeof(x + 255).name}')
	println('x + 256: ${typeof(x + 256).name}')
	println('x * 300: ${typeof(x * 300).name}')
	println('i8(3) + -1: ${typeof(i8(3) + -1).name}')
	println('i8(3) + 200: ${typeof(i8(3) + 200).name}')
	println('i16(3) + 40000: ${typeof(i16(3) + 40000).name}')
	println('u16(3) + 65536: ${typeof(u16(3) + 65536).name}')
	println('u32(7) + 4294967296: ${typeof(u32(7) + 4294967296).name}')
}