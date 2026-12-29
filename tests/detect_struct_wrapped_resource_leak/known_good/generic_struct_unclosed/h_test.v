module main

import crypto.ecdsa

struct Holder[T {
	priv_key ecdsa.PrivateKey
}

fn make_holder() (Holder, int) {
	return Holder{}, 1
}

fn test_holder() {
	_, n := make_holder()
	assert n == 1
}