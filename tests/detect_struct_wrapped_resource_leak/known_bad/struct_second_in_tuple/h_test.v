module main

import crypto.ecdsa

struct FakeServer {
	priv_key ecdsa.PrivateKey
}

fn make_server() (int, FakeServer) {
	return 1, FakeServer{
		priv_key: ecdsa.PrivateKey.new() or { panic(err) }
	}
}

fn test_server() {
	n, server := make_server()
	assert n == 1
}
