module main

import crypto.ecdsa

struct FakeServer {
	priv_key ecdsa.PrivateKey
}

fn (s FakeServer) (FakeServer, int) {
	x := (1)
	return s, x
}
