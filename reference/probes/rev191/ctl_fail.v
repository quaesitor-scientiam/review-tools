// trace: ts.tv_sec is the int field on base and the i64 field on head; a string where []int is wanted is refused on both.
// controls: ctl_pass.v builds and prints on both; ctl_fail.v is refused on both.
module main

import time

fn take(a []int) {
	println(a.len)
}

fn main() {
	_ := time.second
	take(['a'])
}
