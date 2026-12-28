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

fn test_server() {
	s, n := make_server()
	ss, m := make_server()
	defer { unsafe { ss.priv_key.free() } }
	assert n + m == 2
}
