module main

import crypto.ecdsa

struct FakeServer {
	priv_key ecdsa.PrivateKey
	pub_key  ecdsa.PublicKey
}

fn make_server() (FakeServer, int) {
	return FakeServer{}, 1
}

fn test_server() {
	server, n := make_server()
	defer { unsafe { server.priv_key.free() } }
	assert n == 1
}
