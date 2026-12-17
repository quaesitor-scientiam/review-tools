import x.crypto.curve25519

type MyKey = curve25519.PrivateKey

fn main() {
	m := MyKey(*curve25519.PrivateKey.new_from_seed([]u8{len: 32, init: 1})!)
	println(m.bytes()!.hex()[..8] == '00010101' || m.bytes()!.hex().len == 64)
}
