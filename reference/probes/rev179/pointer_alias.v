import x.crypto.curve25519

type KeyPtr = &curve25519.PrivateKey

fn main() {
	k := curve25519.PrivateKey.new()!
	_ := KeyPtr(k)
	println(true)
}
