import x.crypto.curve25519

struct Rev implements curve25519.Derivator {}

fn (r Rev) derive(sec []u8, _opt curve25519.DeriveOpts) ![]u8 {
	return sec.reverse()
}

fn main() {
	println(Rev{}.derive([u8(1), 2], curve25519.DeriveOpts{})! == [u8(2), 1])
}
