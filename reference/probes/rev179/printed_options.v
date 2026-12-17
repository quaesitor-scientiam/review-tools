import x.crypto.curve25519

fn main() {
	text := curve25519.SharedOpts{}.str()
	// one type name before the first brace, and no second one wrapped in it
	println(text.all_before('{').count('SharedOpts') == 1)
}
