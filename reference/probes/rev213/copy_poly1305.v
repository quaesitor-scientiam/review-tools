// trace: key is 32 bytes of 7; val is a plain copy of the Poly1305 value *po
// controls: the program prints 'false' where the compiler accepts it
module main

import x.crypto.poly1305

fn main() {
	key := []u8{len: 32, init: u8(7)}
	mut po := poly1305.new(key)!
	po.update('abc'.bytes())
	val := *po
	println(val.verify([]u8{len: 16}))
}
