module main

// trace: lit_cast prints (u32(0) - one) >> 31 as written in the skill, with u32(0) a cast of a
//   literal and one an untyped const 1; param prints the values.v spelling, (x - one) >> 31 with x u32 0.
// controls: param must print 4294967295 on base -native (output_amd64.txt) and 1 under C.
const one = 1

fn param(x u32) u32 {
	return (x - one) >> 31
}

fn main() {
	println('lit_cast (u32(0) - one) >> 31 = ${(u32(0) - one) >> 31}')
	println('lit_cast_sizeof (u32(0) - sizeof(u8)) >> 31 = ${(u32(0) - sizeof(u8)) >> 31}')
	println('param (x - one) >> 31, x u32 0 = ${param(0)}')
}
