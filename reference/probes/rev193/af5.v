// Probe for -autofree: an AesCipher value returned by a function, never freed by the program.
// trace: 'ret' -> x := as_value(block) is an owned AesCipher sharing block's enc/dec; at the end of
//        its scope -autofree may insert aes__AesCipher__free(&x), wiping block's round keys; the
//        later block.encrypt then gives c4735e... (all-zero schedule) instead of d3585c..., exit 0.
// controls: 'fresh' must print d3585cbf3c7f32f5420923e44950559d (pass row); the default build of
//           'ret' must print the same (fail row for "the copy alone changes the result").
import crypto.aes
import crypto.cipher
import os

fn as_value(b cipher.Block) aes.AesCipher {
	return b as aes.AesCipher
}

fn main() {
	key := []u8{len: 16, init: u8(index + 1)}
	input := []u8{len: aes.block_size, init: u8(index * 3)}
	mut out := []u8{len: aes.block_size}
	mut block := aes.new_cipher(key) or { panic(err) }
	if os.args[1] == 'ret' {
		x := as_value(block)
		println('size ${x.block_size()}')
	}
	block.encrypt(mut out, input)
	println('went on: ${out.hex()}')
}
