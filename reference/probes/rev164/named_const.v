module main
// trace: sub_one(0): x=0 u32, one is an untyped const 1; C wraps u32 0 - 1 to 4294967295 and >> 31 gives 1
// controls: sub_lit(0) must print 1 under C and under the fix; sub_one(0) must print 1 under C
const one = 1
fn sub_lit(x u32) u32 { return (u32(x) - 1) >> 31 }
fn sub_one(x u32) u32 { return (u32(x) - one) >> 31 }
fn sub_sizeof(x u32) u32 { return (u32(x) - sizeof(u8)) >> 31 }
fn main() {
	println("(u32(x) - 1) >> 31 with x 0: ${sub_lit(0)}")
	println("(u32(x) - one) >> 31 with x 0: ${sub_one(0)}")
	println("(u32(x) - sizeof(u8)) >> 31 with x 0: ${sub_sizeof(0)}")
}
