module main

import crypto.ecdsa

struct FakeServer {
	priv_key ecdsa.PrivateKey
}

struct Maker {}

fn make_server[T](x T) (FakeServer, int) {
	return FakeServer{}, 1
}

fn test_server() {
	_, n := make_server(1)
	assert n == 1
}
