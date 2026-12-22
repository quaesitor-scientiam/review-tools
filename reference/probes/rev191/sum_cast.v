// trace: ts.tv_sec is the int field on base and the i64 field on head; it is cast with Sm(x).
// controls: ctl_pass.v builds and prints on both; ctl_fail.v is refused on both.
module main

import time

type Sm = int | string

fn main() {
	_ := time.second
	ts := C.timespec{}
	println(Sm(ts.tv_sec))
}
