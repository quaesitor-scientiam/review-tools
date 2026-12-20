// Named constants beside a narrow operand, and an enum above the signed range, in a normal file,
// where V's C backend is the reference.
// trace: named(120): `b + large` with b u8 120 and large 600; the checker gives the sum the
//        constant's type, so 720; a build that wraps it to 8 bits prints 208
// controls: `literal` (b + 3 with b 255) must be 2 in the C backend; `named` must be 720 in the
//           C backend and on base's -native, and 208 on the reviewed head's -native

const large = 600
const c = 5

enum High as u32 {
	top = 4294967295
}

@[noinline]
fn literal(b u8) i64 {
	return i64(b + 3)
}

@[noinline]
fn named(b u8) i64 {
	return i64(b + large)
}

@[noinline]
fn above(u u32, e High) bool {
	return u > i64(e)
}

@[noinline]
fn spaced(l i64) bool {
	return l < 18_446_744_073_709_551_615
}

@[noinline]
fn difference(u u32) bool {
	return i64(-1) < u - c
}

@[noinline]
fn size(u u32) bool {
	return u < sizeof(u8) - 2
}

fn main() {
	println('literal: ${literal(255)}')
	println('named: ${named(120)}')
	println('enum: ${above(1, .top)}')
	println('spaced: ${spaced(0)}')
	println('difference: ${difference(1)}')
	println('size: ${size(4294967295)}')
}
