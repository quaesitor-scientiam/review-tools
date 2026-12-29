// Probe for rev 214: what gpu.cuda_memory_new of vlang-science/vsl returns for a count whose byte
// size wraps. Built against a vsl tree with `v -cc gcc -path "<parent of vsl>|@vlib|@vmodules" -d cuda`.
// trace: count = 2^61 + 1; with 8-byte elements the product is 2^64 + 8, which wraps to 8.
// controls: must pass = a count of 3 allocates 24 bytes; must fail = a count of -1 is an error.
import vsl.cuda.gpu

fn main() {
	mut ok := gpu.cuda_memory_new[f64](3) or {
		println('control count=3 ERR ${err}')
		return
	}
	println('control count=3 OK size=${ok.size}')
	ok.destroy() or { println('control destroy ERR ${err}') }
	if _ := gpu.cuda_memory_new[f64](-1) {
		println('control count=-1 OK')
	} else {
		println('control count=-1 ERR ${err}')
	}
	count := int((i64(1) << 61) + 1)
	println('sizeof(int)=${sizeof(int)} count=${count}')
	mut m := gpu.cuda_memory_new[f64](count) or {
		println('wrap new ERR ${err}')
		return
	}
	println('wrap new OK size=${m.size} ptr_nil=${isnil(m.ptr)}')
	m.destroy() or { println('wrap destroy ERR ${err}') }
}
