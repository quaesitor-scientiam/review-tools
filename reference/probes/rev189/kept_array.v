// hmac.new with a hash function that keeps its result, or returns a part of its input.
import crypto.hmac
import crypto.sha256

struct Kept {
mut:
	sums map[string][]u8
}

fn main() {
	key := []u8{len: 100, init: u8(index)}
	want := hmac.new(key, 'abc'.bytes(), sha256.sum256, 64).hex()
	mut kept := &Kept{}
	cached := fn [mut kept] (b []u8) []u8 {
		id := b.hex()
		if id !in kept.sums {
			kept.sums[id] = sha256.sum256(b)
		}
		// unsafe: the same memory each time, on purpose.
		return unsafe { kept.sums[id] }
	}
	for i in 1 .. 3 {
		println('cached hash, call ${i}: ${hmac.new(key, 'abc'.bytes(), cached, 64).hex() == want}')
	}
	own := []u8{len: 32, init: 7}
	constant := fn [own] (b []u8) []u8 {
		return unsafe { own[..] }
	}
	println('constant hash: ${hmac.new(key, 'abc'.bytes(), constant, 64).hex()}')
	tail := fn (b []u8) []u8 {
		return unsafe { b[1..] }
	}
	before := key.clone()
	hmac.new(key, 'abc'.bytes(), tail, 64)
	println('hash that returns b[1..]: key unchanged ${key == before}')
}
