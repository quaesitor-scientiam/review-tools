// No fn main: these statements are the body of the implicit main.
mut m := map[string]int{}
m['a'] = 1
p := unsafe { &m['x'] }
q := unsafe { &m['y'] }
unsafe {
	*p = 11
	*q = 22
	println('${*p} ${*q}')
}
