// trace: each line prints the checker type of a sum with a literal at the edge of i8/i16.
// controls: i8(3) + -128 must print i8; i8(3) + -129 is the case under test.
fn main() {
	println("i8(3) + -128: " + typeof(i8(3) + -128).name)
	println("i8(3) + -129: " + typeof(i8(3) + -129).name)
	println("i8(3) + 127: " + typeof(i8(3) + 127).name)
	println("i8(3) + 128: " + typeof(i8(3) + 128).name)
	println("i16(3) + -5: " + typeof(i16(3) + -5).name)
	println("i16(3) + -40000: " + typeof(i16(3) + -40000).name)
}
