// Where a slice of a fixed array lives, against a slice of a heap array.
//
// trace: `fixed[..]` in `unsafe` goes to `c`; `c[0] = 55` leaves `fixed[0]` at 1 when `c` is a copy
// and makes it 55 when `c` is a view, so the row prints `fixed unsafe 1` for a copy.
// controls: `heap unsafe` must print 55 (a slice of a heap array in `unsafe` is a view) and
// `heap clone` must print 1; `Holder.whole` must be in the generated C, `Holder.never_called` not.
struct Holder {
	s [4]u8
}

fn (h Holder) never_called() []u8 {
	return h.s[..]
}

fn (h Holder) whole() []u8 {
	return h.s[..]
}

fn set_first(mut a []u8) {
	a[0] = 55
}

fn is_at(a []u8, p voidptr) bool {
	return a.data == p
}

fn main() {
	mut heap := [u8(1), 2, 3, 4]
	mut a := unsafe { heap[..] }
	a[0] = 55
	println('heap unsafe ${heap[0]}')

	heap2 := [u8(1), 2, 3, 4]
	mut b := heap2.clone()
	b[0] = 55
	println('heap clone ${heap2[0]}')

	fixed := [u8(1), 2, 3, 4]!
	mut c := unsafe { fixed[..] }
	c[0] = 55
	println('fixed unsafe ${fixed[0]}')

	mut d := unsafe { fixed[..2] }
	d[0] = 55
	println('fixed head ${fixed[0]}')

	mut e := unsafe { fixed[2..] }
	e[0] = 55
	println('fixed tail ${fixed[2]}')

	println('heap plain argument is a view: ${is_at(heap[..], heap.data)}')
	println('fixed plain argument is a view: ${is_at(fixed[..], &fixed[0])}')

	mut target := [u8(1), 2, 3, 4]!
	set_first(mut target[..])
	println('fixed mut argument ${target[0]}')

	mut tail := [u8(1), 2, 3, 4]!
	set_first(mut tail[2..])
	println('fixed mut tail argument ${tail[2]}')

	mut held := Holder{}
	set_first(mut held.s[..2])
	println('fixed mut field argument ${held.s[0]}')

	h := Holder{
		s: [u8(1), 2, 3, 4]!
	}
	println('method ${h.whole().len}')
}
