import x.crypto.curve25519

type MyKey = curve25519.PrivateKey

fn main() {
	m := MyKey(*curve25519.PrivateKey.new_from_seed([]u8{len: 32, init: 1})!)
	b := m.bytes()!
	println(b.hex().len == 64)
}
