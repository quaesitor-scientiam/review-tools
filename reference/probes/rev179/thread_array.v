import x.crypto.curve25519

fn main() {
	mut ts := []thread !&curve25519.PrivateKey{}
	ts << spawn curve25519.PrivateKey.new()
	k := ts[0].wait()!
	println(k.bytes()!.len == 32)
}
