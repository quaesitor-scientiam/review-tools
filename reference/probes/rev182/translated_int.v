@[translated]
module main

// The exception of vlang/v PR 34195, in a translated file: a literal on the left of an i32 still
// widens. Rev 182 says an operand of type `int` breaks the sentence on either side.
// trace: int_right(0x7fff_ffff) -> x + 1; `int` is 32 bits in C, so it wraps to -2147483648 there;
//        if -native keeps it at 64 bits it prints 2147483648, which breaks the sentence
// controls: 'small' (x = 1) must be 2 on every build; 'i32 right' must wrap to -2147483648 on head's
//           -native and in C, as the PR says a literal on the right of an i32 keeps 32 bits

@[noinline]
fn int_right(x int) i64 {
	return i64(x + 1)
}

@[noinline]
fn int_left(x int) i64 {
	return i64(1 + x)
}

@[noinline]
fn i32_right(x i32) i64 {
	return i64(x + 1)
}

@[noinline]
fn i32_left(x i32) i64 {
	return i64(1 + x)
}

fn main() {
	println('small: ${int_right(1)}')
	println('i32 right: ${i32_right(0x7fff_ffff)}')
	println('i32 left: ${i32_left(0x7fff_ffff)}')
	println('int right: ${int_right(0x7fff_ffff)}')
	println('int left: ${int_left(0x7fff_ffff)}')
}
