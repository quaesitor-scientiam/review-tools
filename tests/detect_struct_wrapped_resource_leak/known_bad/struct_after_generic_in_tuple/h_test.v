module main

import crypto.ecdsa

struct FakeServer {
	priv_key ecdsa.PrivateKey
}

struct Pair[A, B] {}

fn make_server() (Pair[int, string], FakeServer) {
	return Pair[int, string]{}, FakeServer{}
}

fn test_server() {
	p, s := make_server()
	_ = p
	_ = s
}