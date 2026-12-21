// Whether `d.x = x[..]` shares the memory of `x`.
struct Holder {
mut:
	x []u8
}

fn main() {
	mut x := []u8{len: 4, init: 7}
	mut d := Holder{}
	unsafe {
		d.x = x[..]
	}
	x[0] = 9
	println('d.x = x[..]: shares memory ${d.x[0] == 9}')
}
