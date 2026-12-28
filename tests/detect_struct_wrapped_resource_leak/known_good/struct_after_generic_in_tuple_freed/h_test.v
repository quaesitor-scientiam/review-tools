module main

import crypto.ecdsa

struct FakeServer {
	priv_key ecdsa.PrivateKey
}

fn make_server() (Pair[int, string], FakeServer) {
	return Pair[int, string]{}, FakeServer{}
}

fn test_server() {
	p, s := make_server()
	defer { unsafe { s.priv_key.free() } }
	_ = p
}