// Probe: after AesGcm encrypt/decrypt and free, are values that give the key back left on the heap?
// trace: key k = 1..16, nonce n = 0..11. ekj0 = E(K, nonce||00000001) from a reference cipher made
//        before key_scan_begin (not recorded). forged = tag of the tampered ciphertext, from a
//        reference AesGcm made before begin, encrypting plaintext ^ delta. h = E(K, 0).
//        bit 0 = ekj0, bit 1 = forged tag, bit 2 = h.
// controls: 'control' keeps g live (no free) and must report bit 2 (pass row for the
//           search); 'nothing' runs no AES at all inside the window and must report 0 (fail row).
import crypto.aes
import os

#flag @VEXEROOT/vlib/crypto/subtle/testdata/key_scan.o
#include "@VEXEROOT/vlib/builtin/track_heap_decls.h"

fn C.key_scan_reset()
fn C.key_scan_add(pattern voidptr, size i32)
fn C.key_scan_begin()
fn C.key_scan_end() u64

fn main() {
	row := os.args[1]
	key := []u8{len: 16, init: u8(index + 1)}
	nonce := []u8{len: aes.gcm_nonce_size, init: u8(index)}
	plaintext := 'a message of some length, 40 bytes long'.bytes()
	mut j0 := []u8{len: 16}
	for i in 0 .. 12 {
		j0[i] = nonce[i]
	}
	j0[15] = 1
	refc := aes.new_cipher(key) or { panic(err) }
	mut ekj0 := []u8{len: 16}
	refc.encrypt(mut ekj0, j0)
	mut h := []u8{len: 16}
	refc.encrypt(mut h, []u8{len: 16})
	refg := aes.new_aes_gcm(key) or { panic(err) }
	good := refg.encrypt(plaintext, nonce, []u8{}) or { panic(err) }
	mut p2 := plaintext.clone()
	p2[0] ^= 0x55
	forged_full := refg.encrypt(p2, nonce, []u8{}) or { panic(err) }
	forged := forged_full[forged_full.len - 16..].clone()
	mut tampered := good.clone()
	tampered[0] ^= 0x55 // same body as forged_full, with the tag of `good`
	rk := refc as &aes.AesCipher
	_ = rk
	C.key_scan_reset()
	C.key_scan_add(ekj0.data, 16)
	C.key_scan_add(forged.data, 16)
	C.key_scan_add(h.data, 16)
	C.key_scan_begin()
	if row != 'nothing' {
		mut g := aes.new_aes_gcm(key) or { panic(err) }
		if row in ['encrypt', 'control', 'both'] {
			ct := g.encrypt(plaintext, nonce, []u8{}) or { panic(err) }
			assert ct == good
		}
		if row in ['decrypt_bad', 'both', 'control'] {
			if _ := g.decrypt(tampered, nonce, []u8{}) {
				panic('tampered message accepted')
			}
		}
		if row != 'control' {
			unsafe { g.free() }
		}
	}
	found := C.key_scan_end()
	println('${row}: found ${found:04b} (bit0 E(K,J0), bit1 forged tag, bit2 H)')
}
