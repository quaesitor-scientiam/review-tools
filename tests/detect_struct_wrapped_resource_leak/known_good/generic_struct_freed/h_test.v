module main

import crypto.ecdsa

struct Holder[T] {
	priv_key ecdsa.PrivateKey
}

fn make_holder() (Holder[int], int) {
	return Holder[int]{}, 1
}

fn test_holder() {
	h, n := make_holder()
	defer { unsafe { h.priv_key.free() } }
	assert n == 1
}