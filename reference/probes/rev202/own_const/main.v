// trace: m.width is 3, main's width is 1; the zero value built here has m's three elements: "0 0".
module main

import m

const width = 1

fn main() {
	z := m.Zero{}
	m.show(z)
	println(width)
}
