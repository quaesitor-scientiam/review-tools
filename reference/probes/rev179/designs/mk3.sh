#!/bin/bash
# trace: name=01_basic -> $D/01_basic.vt holds `import IMP as c`; run.sh turns IMP into x.crypto.curve25519 (old) or crypto.x25519 (new) and `MUT ` into `mut ` or nothing
# controls: 01_basic must pass in all three variants; 00_bad must fail in all three
D=$HOME/pr5/t3
rm -rf $D; mkdir -p $D; cd $D
P='import IMP as c
fn mk(n u8) !&c.PrivateKey { return c.PrivateKey.new_from_seed([]u8{len: 32, init: u8(index) + n})! }
struct Rev {}
fn (r Rev) derive(sec []u8, opt c.DeriveOpts) ![]u8 { return sec.reverse() }
'
w(){ { echo "$P"; cat; } > $1.vt; }
w 00_bad <<'E'
fn main() { x := c.no_such_thing() println(x) }
E
w 01_basic <<'E'
fn main() {
 mut a := mk(1)!
 println(a.public_key()!.bytes()!.hex())
}
E
w a_arr_inferred_param <<'E'
fn n(l []&c.PublicKey) int { return l.len }
fn main() {
 mut a := mk(1)!
 l := [a.public_key()!]
 println(n(l))
}
E
w b_map_inferred_param <<'E'
fn n(l map[string]&c.PublicKey) int { return l.len }
fn main() {
 mut a := mk(1)!
 l := {'k': a.public_key()!}
 println(n(l))
}
E
w c_closure_ret <<'E'
fn run(f fn () !&c.PublicKey) !int { return f()!.bytes()!.len }
fn main() {
 mut a := mk(1)!
 f := fn [mut a] () !&c.PublicKey { return a.public_key() }
 println(run(f)!)
}
E
w d_iface_new <<'E'
interface Src { next() !&c.PrivateKey }
struct Ss {}
fn (s Ss) next() !&c.PrivateKey { return c.PrivateKey.new_from_seed([]u8{len: 32, init: 3}) }
fn main() {
 s := Src(Ss{})
 println(s.next()!.bytes()!.len)
}
E
w e_embed_passed_iface <<'E'
interface Keyish { equal(o c.PublicKey) bool }
struct Ss { c.PublicKey }
fn f(k Keyish, p c.PublicKey) bool { return k.equal(p) }
fn main() {
 mut a := mk(1)!
 p := a.public_key()!
 println(f(Ss{PublicKey: *p}, *p))
}
E
w f_attr_generic_ret <<'E'
fn first[T](l []T) T { return l[0] }
fn main() {
 mut a := mk(1)!
 p := first([a.public_key()!])
 println(p.bytes()!.hex())
}
E
w g_fn_array <<'E'
fn main() {
 l := [c.PublicKey.new_from_bytes]
 println(l[0]([]u8{len: 32, init: 4})!.bytes()!.hex())
 mut m := []fn (b []u8) !&c.PublicKey{}
 m << c.PublicKey.new_from_bytes
 println(m.len)
}
E
w h_opts_generic <<'E'
fn is_opts[T](t T) bool { $if T is c.SharedOpts { return true } $else { return false } }
fn is_der[T](t T) bool { $if T is c.Derivator { return true } $else { return false } }
fn main() {
 println(is_opts(c.SharedOpts{}))
 println(is_der(c.SharedOpts{}.derivator))
 println(is_der(Rev{}))
}
E
w i_generic_method_if <<'E'
fn kind[T](t T) string { $if T is c.PublicKey { return 'pk' } $else $if T is c.PrivateKey { return 'sk' } $else { return 'other' } }
fn main() {
 mut a := mk(1)!
 x := *a.public_key()!
 println(kind(x))
 println(kind(*a))
}
E
w j_der_as_else <<'E'
fn main() {
 d := c.Derivator(Rev{})
 if d is Rev { println('smart') }
 r := d as Rev
 println(r.derive([u8(1), 2])!.hex())
}
E
w k_lock_shared_key <<'E'
struct Hh { mut: l []&c.PublicKey }
fn main() {
 mut a := mk(1)!
 shared h := Hh{}
 lock h { h.l << a.public_key()! }
 rlock h { println(h.l.len) }
}
E
w l_struct_method_generic <<'E'
struct Cache[T] { mut: items map[string]T }
fn (mut s Cache[T]) put(k string, v T) { s.items[k] = v }
fn main() {
 mut a := mk(1)!
 mut s := Cache[&c.PublicKey]{}
 s.put('a', a.public_key()!)
 println(s.items.len)
}
E
w m_match_derivator_default <<'E'
fn main() {
 o := c.SharedOpts{derivator: Rev{}}
 match o.derivator { Rev { println('rev') } else { println('raw') } }
}
E
w n_thread_x_new <<'E'
fn main() {
 mut t := []thread !&c.PublicKey{}
 t << spawn c.PublicKey.new_from_bytes([]u8{len: 32, init: 4})
 println(t.wait()!.len)
}
E
