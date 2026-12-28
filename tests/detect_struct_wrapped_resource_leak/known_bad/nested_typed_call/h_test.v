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
	_, n := make_server[map[string]int]()
	assert n == 1
}
