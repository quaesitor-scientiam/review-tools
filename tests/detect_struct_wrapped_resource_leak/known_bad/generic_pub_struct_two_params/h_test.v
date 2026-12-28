module main

import crypto.ecdsa

pub struct Holder[T, U] {
	priv_key ecdsa.PrivateKey
}

fn make_holder() (Holder[int, string], int) {
	return Holder[int, string]{}, 1
}

fn test_holder() {
	h, n := make_holder()
	assert n == 1
	_ = h
}