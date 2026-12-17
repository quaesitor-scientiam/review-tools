import x.crypto.curve25519

struct W {
	curve25519.PublicKey
}

fn main() {
	mut k := curve25519.PrivateKey.new()!
	w := W{
		PublicKey: *k.public_key()!
	}
	println(w.bytes()!.len == 32)
}
