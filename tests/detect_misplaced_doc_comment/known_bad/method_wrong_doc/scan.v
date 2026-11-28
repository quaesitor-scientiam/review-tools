module m

struct S {}

// close ends the stream.
@[inline]
fn (mut s S) flush() {}
