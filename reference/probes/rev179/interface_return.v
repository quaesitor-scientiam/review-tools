import x.crypto.curve25519

interface Pub {
mut:
	public_key() !&curve25519.PublicKey
}

fn main() {
	mut k := curve25519.PrivateKey.new()!
	mut p := Pub(k)
	println(p.public_key()!.bytes()!.len == 32)
}
