// Probe: what does each handle of an AesCipher do after `free` ran on another handle?
// trace: arg 'copy_after_orig' -> block is &AesCipher in a cipher.Block; c2 := block as aes.AesCipher
//        is a value copy whose enc/dec point at the same arrays; free(block) wipes + releases;
//        c2.encrypt reads c2.enc.len (still 44/60) -> no panic -> prints 'went on: <hex>'.
// controls: 'fresh' must print the correct ciphertext with no panic (pass row);
//           'orig_after_orig' must panic with 'cipher used after free' (fail row).
import crypto.aes
import os

fn hexs(b []u8) string {
	return b.hex()
}

fn main() {
	key := []u8{len: 16, init: u8(index + 1)}
	input := []u8{len: aes.block_size, init: u8(index * 3)}
	mut out := []u8{len: aes.block_size}
	mut block := aes.new_cipher(key) or { panic(err) }
	row := os.args[1]
	match row {
		'fresh' {
			block.encrypt(mut out, input)
			println('went on: ${hexs(out)}')
		}
		'orig_after_orig' {
			if mut block is aes.AesCipher {
				unsafe { block.free() }
			}
			block.encrypt(mut out, input)
			println('went on: ${hexs(out)}')
		}
		'copy_after_orig' {
			// free the original, then use a copy made before
			mut c2 := block as aes.AesCipher
			if mut block is aes.AesCipher {
				unsafe { block.free() }
			}
			c2.encrypt(mut out, input)
			println('went on: ${hexs(out)}')
		}
		'orig_after_copy' {
			// free a copy, then use the original
			mut c2 := block as aes.AesCipher
			unsafe { c2.free() }
			block.encrypt(mut out, input)
			println('went on: ${hexs(out)}')
		}
		'both' {
			mut c2 := block as aes.AesCipher
			unsafe { c2.free() }
			if mut block is aes.AesCipher {
				unsafe { block.free() }
			}
			println('both freed, no crash')
		}
		'scoped_copy' {
			// no free in the program: a copy in a scope of its own
			{
				c2 := block as aes.AesCipher
				println('copy block size ${c2.block_size()}')
			}
			block.encrypt(mut out, input)
			println('went on: ${hexs(out)}')
		}
		else {
			println('unknown row')
		}
	}
}
