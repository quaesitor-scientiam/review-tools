import x.crypto.curve25519

fn main() {
	k := curve25519.PrivateKey.new()!
	f := curve25519.PrivateKey.public_key
	println(f(k)!.bytes()!.len == 32)
}
