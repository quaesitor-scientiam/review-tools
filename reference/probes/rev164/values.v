module main

// trace: digit(47) computes c - 48 with c u8 47; base widens to i64, so it prints -1.
// controls: byte_eq(3, 4) must print 0 on every build; digit(47) must print -1 under the C backend.
const one = 1

fn byte_eq(x u8, y u8) int {
	return int((u32(x ^ y) - 1) >> 31)
}

fn digit(c u8) int {
	return int(c - 48)
}

fn digit16(h u16) int {
	return int(h - 48)
}

fn returned16(h u16) i64 {
	return h + 1
}

fn cast_i64(x u8) i64 {
	return i64(x + 1)
}

fn cast_u16(x u8) u16 {
	return u16(x * 2)
}

fn take(v i64) i64 {
	return v
}

fn passed(x u8) i64 {
	return take(x + 1)
}

fn returned(x u8) i64 {
	return x + 1
}

fn nested(x u8) i64 {
	return 1000 + (x + 1)
}

fn indexed(a []int, x u8) int {
	return a[x + 1]
}

fn const_one(x u32) u32 {
	return (x - one) >> 31
}

fn size_of(x u32) u32 {
	return (x - sizeof(u8)) >> 31
}

fn main() {
	a := []int{len: 300, init: index}
	println('byte_eq(3, 4) = ${byte_eq(3, 4)}')
	println('byte_eq(3, 3) = ${byte_eq(3, 3)}')
	println('int(c - 48), c 47 = ${digit(47)}')
	println('int(h - 48), h u16 47 = ${digit16(47)}')
	println('h + 1 returned as i64, h u16 65535 = ${returned16(65535)}')
	println('i64(x + 1), x 255 = ${cast_i64(255)}')
	println('u16(x * 2), x 200 = ${cast_u16(200)}')
	println('x + 1 passed to i64, x 255 = ${passed(255)}')
	println('x + 1 returned as i64, x 255 = ${returned(255)}')
	println('1000 + (x + 1), x 255 = ${nested(255)}')
	println('arr[x + 1], x 255 = ${indexed(a, 255)}')
	println('(u32(0) - one) >> 31 = ${const_one(0)}')
	println('(u32(0) - sizeof(u8)) >> 31 = ${size_of(0)}')
}