import x.crypto.curve25519

struct Rev {}

fn (r Rev) derive(sec []u8, _opt curve25519.DeriveOpts) ![]u8 {
	return sec.reverse()
}

fn is_rev(d curve25519.Derivator) bool {
	return match d {
		Rev { true }
		else { false }
	}
}

fn main() {
	println(is_rev(Rev{}))
}
