// trace: full has len 64 cap 64; trim(32) -> len 32 cap 64; clone copies cap 64 with the bytes past len; a slice has cap = its len
// controls: a literal 32 byte array clones to cap 32 (must show 0 left); the trimmed array itself must show 32 left
import crypto.subtle

fn left(a []u8) int {
	mut n := 0
	for i in a.len .. a.cap {
		// unsafe: i < a.cap, so the read stays inside the array's memory
		if unsafe { (&u8(a.data))[i] } == 0xAA {
			n++
		}
	}
	return n
}

fn show(name string, a []u8) {
	println('${name}: len=${a.len} cap=${a.cap} secret bytes past len=${left(a)}')
}

fn main() {
	mut trimmed := []u8{len: 64, init: 0xAA}
	trimmed.trim(32)
	show('control, []u8{len: 32}.clone()', []u8{len: 32, init: 0xAA}.clone())
	show('trimmed.trim(32)', trimmed)
	show('trimmed.clone()', trimmed.clone())
	show('trimmed[..32].clone()', trimmed[..32].clone())
	mut wiped := trimmed.clone()
	subtle.secure_zero(mut wiped)
	println('after secure_zero(mut wiped): wiped[0]=${wiped[0]}')
	show('after secure_zero(mut wiped)', wiped)
	mut popped := []u8{len: 33, init: 0xAA}
	popped.delete_last()
	show('delete_last().clone()', popped.clone())
	mut grown := []u8{}
	for _ in 0 .. 32 {
		grown << 0xAA
	}
	show('32 pushes, clone()', grown.clone())
}
