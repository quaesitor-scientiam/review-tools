module main

import crypto.ecdsa

struct FakeServer {
	priv_key ecdsa.PrivateKey
}

fn make_server() (int], int, FakeServer) {
	return 1, 2, FakeServer{}
}

fn test_server() {
	a, b, s := make_server()
	_ = a
	_ = b
	_ = s
}