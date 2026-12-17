import x.crypto.curve25519 as m

struct Holder {
	opts m.SharedOpts
}

// Under the module's own name (no `as m`) the same check still takes the first branch.
fn main() {
	mut branch := ''
	$for f in Holder.fields {
		$if f.typ is m.SharedOpts {
			branch = 'named'
		} $else $if f.typ is $struct {
			branch = 'struct'
		}
	}
	println(branch == 'named')
}
