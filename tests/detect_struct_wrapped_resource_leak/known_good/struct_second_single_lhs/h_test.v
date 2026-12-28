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
	x := make_server()
	assert x.len == 0
}
