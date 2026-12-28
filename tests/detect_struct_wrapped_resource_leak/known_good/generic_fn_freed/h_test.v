module main

import crypto.ecdsa

struct FakeServer {
	priv_key ecdsa.PrivateKey
}

struct Maker {}

pub fn make_server[T]() (FakeServer, int) {
	return FakeServer{}, 1
}

fn test_server() {
	server, n := make_server[int]()
	defer { unsafe { server.priv_key.free() } }
	assert n == 1
}
