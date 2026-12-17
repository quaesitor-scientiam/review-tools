import x.crypto.curve25519

type AnyKey = curve25519.PrivateKey | curve25519.PublicKey

fn main() {
	mut k := curve25519.PrivateKey.new()!
	s := AnyKey(*k.public_key()!)
	println(s is curve25519.PublicKey)
}
