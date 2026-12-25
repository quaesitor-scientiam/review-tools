// The lookup of `&m[k]` must run after the operand to its left, as `m[k]` does.
// Shape under test: set(mut m) + *(&m['k'])
fn set_key(mut values map[string]int) int {
	values['k'] = 100
	return 0
}

fn grow(mut values map[string]int) int {
	for i in 0 .. 1000 {
		values['key${i}'] = i
	}
	values['k'] = 100
	return 0
}

fn main() {
	mut plain := map[string]int{}
	p := set_key(mut plain) + plain['k']
	mut ints := map[string]int{}
	a := unsafe { set_key(mut ints) + *(&ints['k']) }
	println('inserted: plain ${p} address ${a}')
	mut g1 := {'k': 1}
	q := grow(mut g1) + g1['k']
	mut g2 := {'k': 1}
	b := unsafe { grow(mut g2) + *(&g2['k']) }
	println('grown: plain ${q} address ${b}')
}
