// trace: ts.tv_sec is the int field on base and the i64 field on head; it is passed where Sm is wanted.
// controls: ctl_pass.v builds and prints on both; ctl_fail.v is refused on both.
module main

import time

type Sm = int | string

fn show(s Sm) {
	match s {
		int { println('int ${s}') }
		string { println('string ${s}') }
	}
}

fn main() {
	_ := time.second
	mut ts := C.timespec{}
	ts.tv_sec = 5
	show(ts.tv_sec)
	println('end')
}
