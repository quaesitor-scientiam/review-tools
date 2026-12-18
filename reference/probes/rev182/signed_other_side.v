// The comparison of rev 182: `x + 1 > y` with x u32 1 and y i64 -1.
// trace: row 'claim': f(1, -1) -> x + 1 = 2 at u32; C turns it into i64 beside y, so 2 > -1 is true;
//        the loop runs while it holds, at most 3 times, so it prints 3 when true and 0 when false
// controls: 'y zero' f(1, 0) must be true on every build; 'wrap' f(0xffff_ffff, 0) must be false
//           where x + 1 wraps at 32 bits and true where it is 64 bits
@[noinline]
fn f(x u32, y i64) bool {
	return x + 1 > y
}

@[noinline]
fn loops(x u32, y i64) int {
	mut n := 0
	for x + 1 > y && n < 3 {
		n++
	}
	return n
}

fn main() {
	println('y zero: ${f(1, 0)}')
	println('wrap: ${f(0xffff_ffff, 0)}')
	println('claim: ${f(1, -1)}')
	println('claim loop: ${loops(1, -1)}')
}
