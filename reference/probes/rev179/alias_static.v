import x.crypto.curve25519

type Mine = curve25519.PrivateKey

fn main() {
	key := Mine.new_from_seed([]u8{len: 32, init: 7})!
	println(key.bytes()!.len == 32)
}
