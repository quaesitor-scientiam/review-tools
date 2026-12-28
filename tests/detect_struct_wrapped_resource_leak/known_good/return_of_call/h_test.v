module main

import crypto.ecdsa

struct FakeServer {
	priv_key ecdsa.PrivateKey
}

fn make_server() (FakeServer, int) {
	return FakeServer{
		priv_key: ecdsa.PrivateKey.new() or { panic(err) }
	}, 1
}

fn wrap() (FakeServer, int) {
	// _, n := make_server()
	return make_server()
}
