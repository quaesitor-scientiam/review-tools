// trace: ts.tv_sec is the int field on base and the i64 field on head; it is returned as Sm.
// controls: ctl_pass.v builds and prints on both; ctl_fail.v is refused on both.
module main

import time

type Sm = int | string

fn get(ts C.timespec) Sm {
	return ts.tv_sec
}

fn main() {
	_ := time.second
	println(get(C.timespec{}))
}
