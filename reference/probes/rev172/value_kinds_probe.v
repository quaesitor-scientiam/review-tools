// trace: each fN logs via global-free closure-less mut []string; expected order printed per case
// controls: c_unsafe_int must print [d, after 1]; c_unsafe_void must print [v, d]
struct S {
	a int
}

fn vf(mut log []string) {
	log << 'v'
}

fn mr() (int, string) {
	return 1, 'x'
}

fn opt(ok bool) ?int {
	if ok {
		return 3
	}
	return none
}

interface Ia {
	a int
}

fn c_unsafe_int(mut log []string) int {
	x := unsafe {
		defer {
			log << 'd'
		}
		1
	}
	log << 'after ${x}'
	return x
}

fn c_unsafe_void(mut log []string) {
	unsafe {
		defer {
			log << 'd'
		}
		vf(mut log)
	}
}

fn c_ifexpr(mut log []string, c bool) int {
	x := if c {
		defer {
			log << 'd'
		}
		1
	} else {
		2
	}
	log << 'after ${x}'
	return x
}

fn c_or(mut log []string) int {
	x := opt(false) or {
		defer {
			log << 'd'
		}
		5
	}
	log << 'after ${x}'
	return x
}

fn c_match(mut log []string, n int) int {
	x := match n {
		1 {
			defer {
				log << 'd'
			}
			10
		}
		else {
			20
		}
	}
	log << 'after ${x}'
	return x
}

fn c_multi(mut log []string) int {
	a, b := unsafe {
		defer {
			log << 'd'
		}
		mr()
	}
	log << 'after ${a}${b}'
	return a
}

fn c_ref(mut log []string) int {
	s := S{3}
	p := unsafe {
		defer {
			log << 'd'
		}
		&s
	}
	log << 'after ${p.a}'
	return p.a
}

fn c_iface(mut log []string) int {
	i := unsafe {
		defer {
			log << 'd'
		}
		Ia(S{4})
	}
	log << 'after ${i.a}'
	return i.a
}

fn c_arr(mut log []string) int {
	a := unsafe {
		defer {
			log << 'd'
		}
		[1, 2]
	}
	log << 'after ${a.len}'
	return a.len
}

fn c_map(mut log []string) int {
	m := unsafe {
		defer {
			log << 'd'
		}
		{'a': 1}
	}
	log << 'after ${m.len}'
	return m.len
}

fn c_fn(mut log []string) int {
	f := unsafe {
		defer {
			log << 'd'
		}
		fn () int {
			return 9
		}
	}
	log << 'after ${f()}'
	return 0
}

fn c_loop_break(mut log []string) int {
	mut n := 0
	for {
		n++
		x := unsafe {
			defer {
				log << 'd'
			}
			if n > 1 {
				break
			}
			n
		}
		log << 'x${x}'
	}
	return n
}

fn c_closure(mut log []string) int {
	x := unsafe {
		defer {
			log << 'd'
		}
		f := fn [mut log] () {
			defer {
				log << 'inner'
			}
			log << 'in'
		}
		f()
		3
	}
	log << 'after ${x}'
	return x
}

fn c_thenreturn(mut log []string) int {
	x := unsafe {
		defer {
			log << 'd1'
		}
		if log.len > 100 {
			return 7
		}
		1
	}
	log << 'after'
	return x
}

fn c_string_interp(mut log []string) string {
	s := unsafe {
		defer {
			log << 'd'
		}
		'v${log.len}'
	}
	return s
}

fn main() {
	mut l := []string{}
	c_unsafe_int(mut l)
	println('unsafe_int ${l}')
	l.clear()
	c_unsafe_void(mut l)
	println('unsafe_void ${l}')
	l.clear()
	c_ifexpr(mut l, true)
	println('ifexpr ${l}')
	l.clear()
	c_or(mut l)
	println('or ${l}')
	l.clear()
	c_match(mut l, 1)
	println('match ${l}')
	l.clear()
	c_multi(mut l)
	println('multi ${l}')
	l.clear()
	c_ref(mut l)
	println('ref ${l}')
	l.clear()
	c_iface(mut l)
	println('iface ${l}')
	l.clear()
	c_arr(mut l)
	println('arr ${l}')
	l.clear()
	c_map(mut l)
	println('map ${l}')
	l.clear()
	c_fn(mut l)
	println('fn ${l}')
	l.clear()
	c_loop_break(mut l)
	println('loopbreak ${l}')
	l.clear()
	c_closure(mut l)
	println('closure ${l}')
	l.clear()
	c_thenreturn(mut l)
	println('thenreturn ${l}')
	l.clear()
	s := c_string_interp(mut l)
	println('interp ${s} ${l}')
}


