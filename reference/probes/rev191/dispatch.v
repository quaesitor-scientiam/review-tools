// trace: ts.tv_sec is the int field on base and the i64 field on head; each line prints which branch the type takes.
// controls: ctl_pass.v builds and prints on both; ctl_fail.v is refused on both.
module main

import time

type Num = int | i64

fn which[T](v T) string {
	$if T is int {
		return 'T int'
	} $else $if T is i64 {
		return 'T i64'
	}
	return 'T other'
}

fn main() {
	_ := time.second
	ts := C.timespec{}
	n := Num(ts.tv_sec)
	println(n is int)
	match n {
		int { println('match int') }
		i64 { println('match i64') }
	}
	println(which(ts.tv_sec))
	$for f in C.timespec.fields {
		$if f.typ is int {
			println('field int')
		} $else {
			println('field other')
		}
	}
	u := u32(1)
	println(typeof(u + ts.tv_sec).name)
}
