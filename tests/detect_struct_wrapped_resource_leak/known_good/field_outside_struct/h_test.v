module main

import crypto.ecdsa

fn sign(
	priv_key ecdsa.PrivateKey
) (int, int) {
	return 1, 2
}

fn test_sign() {
	a, b := sign(ecdsa.PrivateKey{})
	assert a + b == 3
}
