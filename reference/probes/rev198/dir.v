// No fn main. The directive cuts the top-level statements in two parts.
mut m := map[string]int{}
p := unsafe { &m['x'] }
#include <stdio.h>
q := unsafe { &m['y'] }
unsafe {
	*p = 11
	*q = 22
	println('${*p} ${*q}')
}
