// trace: Item.n defaults to 7 and Def.n to 5: the omitted sums hold them: "item 7" then "alias 5".
module main

struct Item {
	n int = 7
}

type Su = Item | int

struct Def {
	n int = 5
}

type DefA = Def
type Als = [2]DefA | int

struct H {
	a Su
}

struct G {
	a Als
}

fn main() {
	h := H{}
	a := h.a
	match a {
		Item { println('item ${a.n}') }
		int {}
	}
	g := G{}
	b := g.a
	match b {
		[2]DefA { println('alias ${b[1].n}') }
		int {}
	}
}
