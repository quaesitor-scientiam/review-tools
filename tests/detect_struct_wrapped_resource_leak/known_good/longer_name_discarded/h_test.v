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

fn make_server_other(x int) (int, int) {
	return x, x
}

fn test_other() {
	_, m := make_server_other(1)
	assert m == 1
}
