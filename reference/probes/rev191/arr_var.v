// trace: ts.tv_sec is the int field on base and the i64 field on head; [ts.tv_sec] is passed where []int is wanted.
// controls: ctl_pass.v builds and prints on both; ctl_fail.v is refused on both.
module main

import time

fn take(a []int) {
	println(a.len)
}

fn main() {
	_ := time.second
	ts := C.timespec{}
	x := [ts.tv_sec]
	println(typeof(x).name)
	take(x)
}
