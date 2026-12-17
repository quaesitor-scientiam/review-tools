import x.crypto.curve25519

fn main() {
	mut k := curve25519.PrivateKey.new()!
	println(k.public_key()!.bytes()!.len == 32)
}
