// Which compile-time names are true under `-d syscalls`?
// trace: built with `./v -cc gcc -d syscalls run flags_probe.v` -> prints
//        'syscalls=true freestanding=?' ; built without -d -> 'syscalls=false ...'.
// controls: must print syscalls=false = the plain build; must print syscalls=true = the -d build.
fn main() {
	mut s := false
	mut f := false
	$if syscalls {
		s = true
	}
	$if freestanding {
		f = true
	}
	println('syscalls=${s} freestanding=${f}')
}
