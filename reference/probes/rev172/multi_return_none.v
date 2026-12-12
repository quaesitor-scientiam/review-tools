// trace: f returns (block ending in none, 2): first value none, second 2, defer and stmt run once
// controls: pass = "p07 a=none b=2 log=['stmt', 'd']"; fail = C error or log missing 'stmt'/'d'
fn f(mut log []string) (?int, int) {
	return $if windows {
		defer {
			log << 'd'
		}
		log << 'stmt'
		none
	} $else {
		defer {
			log << 'd'
		}
		log << 'stmt'
		none
	}, 2
}

fn main() {
	mut log := []string{}
	a, b := f(mut log)
	s := if v := a { '${v}' } else { 'none' }
	println('p07 a=${s} b=${b} log=${log}')
}
