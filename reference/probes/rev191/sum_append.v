// trace: ts.tv_sec is the int field on base and the i64 field on head; it is appended to a []Sm.
// controls: ctl_pass.v builds and prints on both; ctl_fail.v is refused on both.
module main

import time

type Sm = int | string

fn main() {
	_ := time.second
	ts := C.timespec{}
	mut a := []Sm{}
	a << ts.tv_sec
	println(a.len)
}
