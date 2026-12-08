module main

// trace: i8(3) + -200: the literal -200 is below i8's minimum; the checker's type is printed.
// controls: i8(3) + -1 must print i8 (a negative literal that fits); u8(3) + -1 must print int.
fn main() {
	println('i8(3) + -1: ${typeof(i8(3) + -1).name}')
	println('u8(3) + -1: ${typeof(u8(3) + -1).name}')
	println('i8(3) + -200: ${typeof(i8(3) + -200).name}')
	println('i8(3) + -128: ${typeof(i8(3) + -128).name}')
	println('i8(3) + -129: ${typeof(i8(3) + -129).name}')
	println('i16(3) + -40000: ${typeof(i16(3) + -40000).name}')
	println('i16(3) + -5: ${typeof(i16(3) + -5).name}')
	println('i32(3) + 3000000000: ${typeof(i32(3) + 3000000000).name}')
}
