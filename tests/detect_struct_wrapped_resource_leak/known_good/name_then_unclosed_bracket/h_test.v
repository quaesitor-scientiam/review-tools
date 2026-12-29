module main

import crypto.ecdsa

struct FakeServer {
	priv_key ecdsa.PrivateKey
}

fn make_server(x int) (FakeServer, int) {
	return FakeServer{}, x
}

fn test_server() {
	server, n := make_server(1)
	defer { unsafe { server.priv_key.free() } }
	assert n == 1
}

// A list of servers would be make_server[
