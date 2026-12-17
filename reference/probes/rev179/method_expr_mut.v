import x.crypto.curve25519

fn main() {
	mut k := curve25519.PrivateKey.new()!
	f := curve25519.PrivateKey.public_key
	println(f(mut k)!.bytes()!.len == 32)
}
