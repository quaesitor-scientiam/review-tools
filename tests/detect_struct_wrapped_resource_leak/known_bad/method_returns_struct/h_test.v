module main

import crypto.ecdsa

struct FakeServer {
	priv_key ecdsa.PrivateKey
}

struct Maker {}

fn (m Maker) make_server() (FakeServer, int) {
	return FakeServer{}, 1
}

fn test_server() {
	server, n := Maker{}.make_server()
	assert n == 1
}
