// trace: x is u8 255, h is u16 3, s is i16 3; each line prints the checker's type of one expression.
// controls: `x + 255` must print u8 (in range); `x + 256` must print int (out of range).
const one = 1

fn main() {
	x := u8(255)
	h := u16(3)
	s := i16(3)
	println('control x + 255: ${typeof(x + 255).name}')
	println('control x + 256: ${typeof(x + 256).name}')
	println('x + -255: ${typeof(x + -255).name}')
	println('x + -0: ${typeof(x + -0).name}')
	println('x + +1: ${typeof(x + +1).name}')
	println('x - 256: ${typeof(x - 256).name}')
	println('x & 256: ${typeof(x & 256).name}')
	println('x << 300: ${typeof(x << 300).name}')
	println('x >> 300: ${typeof(x >> 300).name}')
	println('x % 256: ${typeof(x % 256).name}')
	println('256 + x: ${typeof(256 + x).name}')
	println('h + 65535: ${typeof(h + 65535).name}')
	println('h + 65536: ${typeof(h + 65536).name}')
	println('h + -65535: ${typeof(h + -65535).name}')
	println('s + 32767: ${typeof(s + 32767).name}')
	println('s + 32768: ${typeof(s + 32768).name}')
	println('s + -32768: ${typeof(s + -32768).name}')
	println('s + -32769: ${typeof(s + -32769).name}')
	println('x + 0x100: ${typeof(x + 0x100).name}')
	println('x + (256): ${typeof(x + (256)).name}')
	println('x + one: ${typeof(x + one).name}')
}
