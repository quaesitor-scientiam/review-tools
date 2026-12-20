@[translated]
module main

// Operands that are expressions of constants, in a translated file, where C is the reference.
// trace: negated(1): `u > -two` with u u32 1; C converts -2 to unsigned, 4294967294, so false;
//        a build that compares by value says 1 > -2, true
// controls: `plain` (u > two, 1 > 2) must be false on every build; `negated` must be false in C
//           and on base's -native, and true on the reviewed head's -native

const two = 2

@[noinline]
fn negated(u u32) bool {
	return u > -two
}

@[noinline]
fn shifted(u u32) bool {
	return u > (-two >> 1)
}

@[noinline]
fn rune_sum(l i64) bool {
	return l < `a` - 100
}

@[noinline]
fn narrow_sum(b u8) i64 {
	return i64(b + two)
}

@[noinline]
fn plain(u u32) bool {
	return u > two
}

fn main() {
	println('plain: ${plain(1)}')
	println('negated: ${negated(1)}')
	println('shifted: ${shifted(1)}')
	println('rune sum: ${rune_sum(0)}')
	println('narrow sum: ${narrow_sum(255)}')
}
