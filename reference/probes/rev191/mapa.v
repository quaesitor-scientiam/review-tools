// trace: ts.tv_sec is the int field on base and the i64 field on head; .map(ts.tv_sec) is passed where []int is wanted.
// controls: ctl_pass.v builds and prints on both; ctl_fail.v is refused on both.
module main

import time

fn take(a []int) {
	println(a.len)
}

fn main() {
	_ := time.second
	ts := C.timespec{}
	take([1, 2].map(ts.tv_sec))
}
