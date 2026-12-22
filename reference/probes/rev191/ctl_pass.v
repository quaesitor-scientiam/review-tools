// trace: ts.tv_sec is the int field on base and the i64 field on head; int(ts.tv_sec) is int on both.
// controls: ctl_pass.v builds and prints on both; ctl_fail.v is refused on both.
module main

import time

type Sm = int | string

fn main() {
	_ := time.second
	mut ts := C.timespec{}
	ts.tv_sec = 5
	s := Sm(int(ts.tv_sec))
	match s {
		int { println('int ${s}') }
		string { println('string') }
	}
}
