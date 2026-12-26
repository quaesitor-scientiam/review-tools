// trace: a plain [2]Def field takes Def's default in each element: "5 5".
module main

struct Def {
	n int = 5
}

struct Hold {
	a [2]Def
}

fn main() {
	h := Hold{}
	println('${h.a[0].n} ${h.a[1].n}')
}
