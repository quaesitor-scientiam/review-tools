module m

pub const width = 3

pub type Ints = [width]int | string

pub struct Zero {
pub:
	ints Ints
}

pub fn show(z Zero) {
	ints := z.ints
	if ints is [width]int {
		println('zero ints ${ints[0]} ${ints[2]}')
	}
}
