// Operands whose type in V and in the generated C differ, and an enum above the signed range, in a
// normal file, where V's C backend is the reference.
// trace: size_above(4294967296): `l < sizeof(u8) - 2` with l i64; V's C backend compares it with an
//        u32 of 4294967294 there, so false; a build that keeps the 64 bits of size_t prints true
// controls: `plain` must be true on every build; `size above` must be false in the C backend and on
//           base's -native, and true on the reviewed head's -native

enum High as u32 {
	top = 4294967295
}

@[noinline]
fn plain(u u32, v u64) bool {
	return u < v
}

@[noinline]
fn size_above(l i64) bool {
	return l < sizeof(u8) - 2
}

@[noinline]
fn size_below(i i32) bool {
	return i < sizeof(u8) - 2
}

@[noinline]
fn mixed_sum(u u32, n int, h u64) bool {
	return u + n > h
}

@[noinline]
fn enum_equal(e High) bool {
	return e == .top
}

@[noinline]
fn enum_cast(e High) u64 {
	return u64(e)
}

fn main() {
	println('plain: ${plain(1, 2)}')
	println('size above: ${size_above(4294967296)}')
	println('size below: ${size_below(-1)}')
	println('mixed sum: ${mixed_sum(1, -3, 4294967296)}')
	println('enum equal: ${enum_equal(.top)}')
	println('enum cast: ${enum_cast(.top)}')
}
