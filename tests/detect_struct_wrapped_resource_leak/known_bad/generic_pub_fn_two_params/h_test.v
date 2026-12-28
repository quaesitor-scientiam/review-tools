module main

import crypto.ecdsa

struct FakeServer {
	priv_key ecdsa.PrivateKey
}

struct Maker {}

pub fn make_server[T, U](x T, y U) (FakeServer, int) {
	return FakeServer{}, 1
}

fn test_server() {
	server, n := make_server(1, 'a')
	assert n == 1
}
