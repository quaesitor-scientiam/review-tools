@[translated]
module main

// A sum of 70 literals beside a signed value in a translated file, where the C compiler is the
// reference.
// trace: long_sum(-1, 1): u + 1 + 1 ... is 71 as an u32, and -1 as an u32 is above it, so false; a
//        build that gives up after 64 terms and compares by value prints true
// controls: `short sum` must be false on every build; `long sum` must be false
//           with cc and true on the reviewed head's -native

@[noinline]
fn short_sum(i i32, u u32) bool {
	return i < u + 1 + 1
}

@[noinline]
fn long_sum(i i32, u u32) bool {
	return i < u + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1
}

fn main() {
	println('short sum: ${short_sum(-1, 1)}')
	println('long sum: ${long_sum(-1, 1)}')
}
