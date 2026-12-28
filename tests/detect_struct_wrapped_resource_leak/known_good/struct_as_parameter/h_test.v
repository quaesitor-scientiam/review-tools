module main

import crypto.ecdsa

struct FakeServer {
	priv_key ecdsa.PrivateKey
}

fn take(s FakeServer) int {
	return 1
}

fn test_take() {
	n := take(FakeServer{})
	assert n == 1
}
