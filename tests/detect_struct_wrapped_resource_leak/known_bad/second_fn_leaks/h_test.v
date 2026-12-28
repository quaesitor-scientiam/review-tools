module main

import crypto.ecdsa

struct FakeServer {
	priv_key ecdsa.PrivateKey
}

fn make_a() (FakeServer, int) {
	return FakeServer{}, 1
}

fn make_b() (FakeServer, int) {
	return FakeServer{}, 2
}

fn test_server() {
	a, n := make_a()
	defer { unsafe { a.priv_key.free() } }
	b, m := make_b()
	assert n + m == 3
}
