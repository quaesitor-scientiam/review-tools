module main

import crypto.ecdsa

struct Real {
	/*
	/// struct Decoy1 {
	pubstruct Decoy2 {
	return Decoy3 {
	structDecoy4 {
	struct 9Decoy5 {
	struct   
	struct Decoy6;
	struct Decoy7
	*/
	priv_key ecdsa.PrivateKey
}

fn make_real() (Real, int) {
	return Real{}, 1
}

fn test_real() {
	_, n := make_real()
	assert n == 1
}
