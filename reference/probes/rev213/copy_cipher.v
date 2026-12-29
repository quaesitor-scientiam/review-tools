// trace: key is 32 bytes of 7; d is a plain copy of the cipher value *c
// controls: the program prints two equal hex lines where the compiler accepts it
module main

import x.crypto.chacha20

fn main() {
	key := []u8{len: 32, init: u8(7)}
	nonce := []u8{len: 12, init: u8(3)}
	mut c := chacha20.new_cipher(key, nonce)!
	mut d := *c
	mut o1 := []u8{len: 10}
	mut o2 := []u8{len: 10}
	c.xor_key_stream(mut o1, []u8{len: 10})
	d.xor_key_stream(mut o2, []u8{len: 10})
	println(o1.hex())
	println(o2.hex())
}
