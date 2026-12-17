import x.crypto.curve25519

struct D {}

fn (d D) derive(sec []u8, o curve25519.DeriveOpts) ![]u8 {
	return sec.reverse()
}

struct Holder {
	curve25519.Derivator
}

fn main() {
	h := Holder{
		Derivator: D{}
	}
	println(h.derive([u8(1), 2], curve25519.DeriveOpts{})![0] == 2)
}
