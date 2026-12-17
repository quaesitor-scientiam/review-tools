import x.crypto.curve25519

fn main() {
	mut k := curve25519.PrivateKey.new()!
	f := k.public_key
	println(f()!.bytes()!.len == 32)
}
