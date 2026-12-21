// Which hash functions leave a copy of the padded key after hmac.new: bit 0 key ^ ipad, bit 1 key ^ opad.
import crypto.blake2b
import crypto.blake2s
import crypto.blake3
import crypto.hmac
import crypto.md5
import crypto.ripemd160
import crypto.sha1
import crypto.sha256
import crypto.sha3
import crypto.sha512

#flag @VEXEROOT/vlib/crypto/subtle/testdata/key_scan.o
#include "@VEXEROOT/vlib/builtin/track_heap_decls.h"

@[c_extern]
fn C.key_scan_reset()

@[c_extern]
fn C.key_scan_add(pattern voidptr, size i32)

@[c_extern]
fn C.key_scan_begin()

@[c_extern]
fn C.key_scan_end() u64

fn check(name string, f fn ([]u8) []u8, bs int) {
	key := []u8{len: 32, init: u8(index * 7 + 1)}
	a := []u8{len: 32, init: key[index] ^ 0x36}
	b := []u8{len: 32, init: key[index] ^ 0x5c}
	C.key_scan_reset()
	C.key_scan_add(a.data, 12)
	C.key_scan_add(b.data, 12)
	C.key_scan_begin()
	hmac.new(key, 'abc'.bytes(), f, bs)
	println('${name} ${bs}: ${C.key_scan_end():b}')
}

fn main() {
	check('sha1', sha1.sum, 64)
	check('sha224', sha256.sum224, 64)
	check('sha256', sha256.sum256, 64)
	check('sha256', sha256.sum256, 32)
	check('sha384', sha512.sum384, 128)
	check('sha512', sha512.sum512, 128)
	check('sha512', sha512.sum512, 64)
	check('md5', md5.sum, 64)
	check('ripemd160', fn (b []u8) []u8 {
		mut d := ripemd160.new()
		d.write(b) or { panic(err) }
		return d.sum([])
	}, 64)
	check('blake3', blake3.sum256, 64)
	check('blake2b', blake2b.sum512, 128)
	check('blake2s', blake2s.sum256, 64)
	check('sha3', sha3.sum256, sha3.rate_256)
}
