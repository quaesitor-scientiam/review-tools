module main

// trace: x is u8 255 in types(); (1 + 1) is an infix of two literals, which the checker types as
//   untyped, so x + (1 + 1) is u8; beside the u8 the shift (1 << 2) makes it int. In sub_infix(0) and
//   sub_shift(0), x is u32 0:
//   C wraps 0 - 2 to 4294967294 and >> 31 gives 1; a 64-bit subtract gives 4294967295 through u32.
// controls: sub_lit(0) must print 1 under C; sub_one(0) must print 4294967295 on base -native.
const one = 1

fn sub_lit(x u32) u32 {
	return (u32(x) - 2) >> 31
}

fn sub_one(x u32) u32 {
	return (u32(x) - one) >> 31
}

fn sub_infix(x u32) u32 {
	return (u32(x) - (1 + 1)) >> 31
}

fn sub_shift(x u32) u32 {
	return (u32(x) - (1 << 1)) >> 31
}

fn main() {
	x := u8(255)
	println('type x + (1 + 1), x u8: ${typeof(x + (1 + 1)).name}')
	println('type x + (1 << 2), x u8: ${typeof(x + (1 << 2)).name}')
	println('control sub_lit (u32(x) - 2) >> 31, x 0: ${sub_lit(0)}')
	println('control sub_one (u32(x) - one) >> 31, x 0: ${sub_one(0)}')
	println('sub_infix (u32(x) - (1 + 1)) >> 31, x 0: ${sub_infix(0)}')
	println('sub_shift (u32(x) - (1 << 1)) >> 31, x 0: ${sub_shift(0)}')
}
