#!/bin/bash
# trace: name=01_basic -> $D/01_basic.vt holds `import IMP as c`; run.sh turns IMP into x.crypto.curve25519 (old) or crypto.x25519 (new) and `MUT ` into `mut ` or nothing
# controls: 01_basic must pass in all three variants; 00_bad must fail in all three
D=$HOME/pr5/t
rm -rf $D; mkdir -p $D; cd $D
P='import IMP as c
fn mk(n u8) !&c.PrivateKey { return c.PrivateKey.new_from_seed([]u8{len: 32, init: u8(index) + n})! }
struct Rev {}
fn (r Rev) derive(sec []u8, opt c.DeriveOpts) ![]u8 { return sec.reverse() }
'
w(){ { echo "$P"; cat; } > $1.vt; }
wr(){ cat > $1.vt; }
w 00_bad <<'E'
fn main() { x := c.no_such_thing() println(x) }
E
w 01_basic <<'E'
fn main() { mut a := mk(1)! mut b := mk(2)!
 println(c.derive_shared_secret(MUT a, b.public_key()!)!.hex())
 println(c.derive_shared_secret(MUT a, b.public_key()!, should_derive: true, derivator: Rev{})!.hex())
 mut s := []u8{len: 32, init: 5}
 println(c.x25519(MUT s, b.public_key()!.bytes()!)!.hex()) }
E
w 02_embed_priv <<'E'
struct S { c.PrivateKey mut: n int }
fn main() { a := mk(1)! mut s := S{PrivateKey: *a, n: 3} println(s.public_key()!.bytes()!.hex()) println(s.bytes()!.hex()) }
E
w 03_embed_pub <<'E'
struct S { c.PublicKey n int }
fn main() { mut a := mk(1)! p := a.public_key()! s := S{PublicKey: *p, n: 3} println(s.bytes()!.hex()) println(s.equal(*p)) }
E
w 04_embed_opts <<'E'
struct S { c.SharedOpts n int }
fn main() { mut a := mk(1)! mut b := mk(2)! s := S{should_derive: true, derivator: Rev{}} println(s.should_derive)
 println(c.derive_shared_secret(MUT a, b.public_key()!, s.SharedOpts)!.hex()) }
E
w 04b_embed_opts_init <<'E'
struct S { c.SharedOpts n int }
fn main() { s := S{SharedOpts: c.SharedOpts{should_derive: true}, n: 2} println(s.should_derive) println(s.n) }
E
w 05_embed_iface <<'E'
interface MyD { c.Derivator
 name() string }
struct N {}
fn (n N) derive(sec []u8, opt c.DeriveOpts) ![]u8 { return sec.reverse() }
fn (n N) name() string { return 'n' }
fn main() { d := MyD(N{}) println(d.name()) println(d.derive([u8(1), 2], c.DeriveOpts{})!) }
E
w 05b_embed_iface_pass <<'E'
interface MyD { c.Derivator
 name() string }
struct N {}
fn (n N) derive(sec []u8, opt c.DeriveOpts) ![]u8 { return sec.reverse() }
fn (n N) name() string { return 'n' }
fn use(d c.Derivator) ![]u8 { return d.derive([u8(1), 2], c.DeriveOpts{})! }
fn main() { d := N{} println(use(d)!) m := MyD(d) o := c.SharedOpts{should_derive: true, derivator: m} println(o.derivator.derive([u8(1), 2])!) }
E
w 06_sum_val <<'E'
type K = c.PrivateKey | c.PublicKey
fn d(k K) string { return match k { c.PrivateKey { 'priv ' + (k.bytes() or { [] }).hex() } c.PublicKey { 'pub ' + (k.bytes() or { [] }).hex() } } }
fn main() { mut a := mk(1)! println(d(K(*a))) println(d(K(*a.public_key()!))) println(d(*a)) }
E
w 06b_sum_ptr <<'E'
type K = &c.PrivateKey | &c.PublicKey
fn d(k K) string { return match k { &c.PrivateKey { 'priv' } &c.PublicKey { 'pub' } } }
fn main() { mut a := mk(1)! println(d(K(a))) println(d(K(a.public_key()!))) }
E
w 06c_sum_opts <<'E'
type K = c.SharedOpts | int
fn main() { k := K(c.SharedOpts{should_derive: true}) if k is c.SharedOpts { println(k.should_derive) } }
E
w 06d_sum_iface <<'E'
type K = c.Derivator | int
fn main() { k := K(c.Derivator(Rev{})) if k is c.Derivator { println('der') } }
E
w 07_iface_ret <<'E'
interface PubKeyer { mut: public_key() !&c.PublicKey }
fn f(mut p PubKeyer) string { x := p.public_key() or { return 'err' } return (x.bytes() or { [] }).hex() }
fn main() { mut a := mk(1)! println(f(mut a)) }
E
w 07b_iface_mut_x25519 <<'E'
interface Mul { mut: x25519(point []u8) ![]u8 }
fn f(mut p Mul) string { return (p.x25519([]u8{len: 32, init: 9}) or { [] }).hex() }
fn main() { mut a := mk(1)! println(f(mut a)) }
E
w 07c_iface_bytes <<'E'
interface B { bytes() ![]u8 }
fn f(p B) string { return (p.bytes() or { [] }).hex() }
fn main() { mut a := mk(1)! println(f(a)) println(f(a.public_key()!)) l := [B(a), B(a.public_key()!)] println(l.len) if l[0] is c.PrivateKey { println('priv') } }
E
w 07d_iface_equal <<'E'
interface Eq { equal(other c.PublicKey) bool }
fn main() { mut a := mk(1)! p := a.public_key()! e := Eq(p) println(e.equal(*p)) }
E
w 07e_iface_free <<'E'
interface Fr { mut: free() }
fn main() { mut a := mk(1)! mut f := Fr(a) unsafe { f.free() } println(a.bytes() or { println(err) [] }) }
E
w 08_arrays <<'E'
fn main() { mut a := mk(1)! mut l := []&c.PublicKey{} l << a.public_key()! l << a.public_key()! m := [a.public_key()!, mk(2)!.public_key()!]
 l << m println(l.len) println(l[2].bytes()!.hex()) mut v := []c.PublicKey{} v << *a.public_key()! println(v[0].bytes()!.hex()) println(l[0].equal(*l[1])) }
E
w 08b_array_map <<'E'
fn pubs(mut ks []&c.PrivateKey) ![]&c.PublicKey { mut r := []&c.PublicKey{} for mut k in ks { r << k.public_key()! } return r }
fn main() { mut ks := [mk(1)!, mk(2)!] println(pubs(mut ks)!.len) bs := ks.map(it.bytes()!.hex()) println(bs) }
E
w 08c_array_map_ret <<'E'
fn pubs(ks []&c.PrivateKey) []&c.PublicKey { return ks.map(fn (k &c.PrivateKey) &c.PublicKey { return c.PublicKey.new_from_bytes(k.bytes() or { panic(err) }) or { panic(err) } }) }
fn main() { println(pubs([mk(1)!, mk(2)!]).len) }
E
w 08d_array_map_new <<'E'
fn pubs(bs [][]u8) []&c.PublicKey { return bs.map(c.PublicKey.new_from_bytes(it) or { panic(err) }) }
fn privs(bs [][]u8) []&c.PrivateKey { return bs.map(c.PrivateKey.new_from_seed(it) or { panic(err) }) }
fn main() { b := [[]u8{len: 32, init: 4}, []u8{len: 32, init: 5}] println(pubs(b).len) println(privs(b).len) }
E
w 08e_array_lit_ret <<'E'
fn two() ![]&c.PublicKey { mut a := mk(1)! return [a.public_key()!, c.PublicKey.new_from_bytes([]u8{len: 32, init: 4})!] }
struct H { l []&c.PublicKey }
fn main() { println(two()!.len) mut a := mk(1)! h := H{l: [a.public_key()!]} println(h.l.len) mut z := []&c.PublicKey{} z = [a.public_key()!] println(z.len) }
E
w 09_map <<'E'
fn main() { mut a := mk(1)! mut m := map[string]&c.PublicKey{} m['x'] = a.public_key()! println(m['x'].bytes()!.hex()) n := {'y': a.public_key()!} println(n.len) m = {'z': a.public_key()!} println(m.keys()) }
E
w 09b_map_ret <<'E'
fn f() !map[string]&c.PublicKey { mut a := mk(1)! return {'y': a.public_key()!} }
fn main() { println(f()!.len) }
E
w 10_chan <<'E'
fn main() { mut a := mk(1)! ch := chan &c.PublicKey{cap: 1} ch <- a.public_key()! p := <-ch println(p.bytes()!.hex()) }
E
w 11_threads <<'E'
fn main() { mut a := mk(1)! mut t := []thread !&c.PublicKey{} t << spawn a.public_key() r := t.wait()! println(r.len) }
E
w 11b_threads_own <<'E'
fn w(n u8) !&c.PublicKey { mut a := mk(n)! return a.public_key()! }
fn main() { mut t := []thread !&c.PublicKey{} t << spawn w(1) t << spawn w(2) r := t.wait()! println(r.len) println(r[1].bytes()!.hex()) }
E
w 11c_thread_one <<'E'
fn main() { mut a := mk(1)! t := spawn a.public_key() println(t.wait()!.bytes()!.hex()) u := spawn a.x25519([]u8{len: 32, init: 9}) println(u.wait()!.hex()) }
E
w 11d_thread_new <<'E'
fn main() { mut t := []thread !&c.PrivateKey{} t << spawn c.PrivateKey.new() r := t.wait()! println(r.len) }
E
w 11e_thread_field <<'E'
struct W { mut: t thread !&c.PublicKey }
fn main() { mut a := mk(1)! s := W{t: spawn a.public_key()} println(s.t.wait()!.bytes()!.hex()) }
E
w 12_alias_val <<'E'
type MyK = c.PrivateKey
fn main() { a := mk(1)! mut k := MyK(*a) println(k.public_key()!.bytes()!.hex()) println(k.bytes()!.hex()) }
E
w 12b_alias_static <<'E'
type MyK = c.PrivateKey
type MyP = c.PublicKey
fn main() { mut k := MyK.new_from_seed([]u8{len: 32, init: 3})! println(k.public_key()!.bytes()!.hex()) p := MyP.new_from_bytes([]u8{len: 32, init: 3})! println(p.bytes()!.hex()) }
E
w 12c_alias_ptr <<'E'
type MyK = &c.PrivateKey
fn main() { a := mk(1)! mut k := MyK(a) println(k.bytes()!.hex()) println(k.public_key()!.bytes()!.hex()) }
E
w 12d_alias_ptr_pub <<'E'
type MyP = &c.PublicKey
fn main() { mut a := mk(1)! p := MyP(a.public_key()!) println(p.bytes()!.hex()) }
E
w 12e_alias_param <<'E'
type MyP = c.PublicKey
fn f(p MyP) string { return (p.bytes() or { [] }).hex() }
fn g(p &MyP) string { return (p.bytes() or { [] }).hex() }
fn main() { mut a := mk(1)! println(f(*a.public_key()!)) println(g(a.public_key()!)) }
E
w 12f_alias_chain_or <<'E'
type MyK = c.PrivateKey
fn main() { a := mk(1)! mut k := MyK(*a) p := k.public_key() or { panic(err) }.bytes() or { panic(err) } println(p.hex()) println((k.public_key()!).equal(*k.public_key()!)) }
E
w 12g_alias_methods <<'E'
type MyK = c.PrivateKey
fn (mut k MyK) id() !string { return k.public_key()!.bytes()!.hex() }
fn main() { a := mk(1)! mut k := MyK(*a) println(k.id()!) }
E
w 12h_alias_opts <<'E'
type MyO = c.SharedOpts
type MyD = c.Derivator
fn main() { mut a := mk(1)! mut b := mk(2)! o := MyO{should_derive: true, derivator: Rev{}} println(c.derive_shared_secret(MUT a, b.public_key()!, o)!.hex()) d := MyD(Rev{}) println(d.derive([u8(1), 2])!) }
E
w 12i_alias_mutarg <<'E'
type MyK = c.PrivateKey
fn main() { a := mk(1)! mut b := mk(2)! mut k := MyK(*a) println(c.derive_shared_secret(MUT k, b.public_key()!)!.hex()) }
E
w 13_fntype <<'E'
type KF = fn (mut k c.PrivateKey) ![]u8
fn f(mut k c.PrivateKey) ![]u8 { return k.public_key()!.bytes()! }
fn main() { mut a := mk(1)! g := KF(f) println(g(mut a)!.hex()) }
E
w 13b_fnval_new <<'E'
fn run(f fn () !&c.PrivateKey) !int { return f()!.bytes()!.len }
fn run2(f fn ([]u8) !&c.PrivateKey) !int { return f([]u8{len: 32, init: 3})!.bytes()!.len }
fn main() { println(run(c.PrivateKey.new)!) println(run2(c.PrivateKey.new_from_seed)!) }
E
w 13c_fnval_free_fns <<'E'
fn main() { f := c.x25519 mut s := []u8{len: 32, init: 5} println(f(MUT s, []u8{len: 32, init: 9})!.hex()) g := c.derive_shared_secret mut a := mk(1)! mut b := mk(2)! println(g(MUT a, *b.public_key()!, c.SharedOpts{})!.hex()) }
E
w 13d_fnval_typed <<'E'
type XF = fn (MUT s []u8, p []u8) ![]u8
type DF = fn (MUT k c.PrivateKey, r c.PublicKey, o c.SharedOpts) ![]u8
struct T { f XF = c.x25519 }
fn main() { t := T{} mut s := []u8{len: 32, init: 5} println(t.f(MUT s, []u8{len: 32, init: 9})!.hex()) }
E
w 13e_fnval_typed_derive <<'E'
type DF = fn (MUT k c.PrivateKey, r c.PublicKey, o c.SharedOpts) ![]u8
fn main() { f := DF(c.derive_shared_secret) mut a := mk(1)! mut b := mk(2)! println(f(MUT a, *b.public_key()!, c.SharedOpts{})!.hex()) }
E
w 14_mval_pub <<'E'
fn main() { mut a := mk(1)! f := a.public_key println(f()!.bytes()!.hex()) }
E
w 14b_mval_x <<'E'
fn main() { mut a := mk(1)! f := a.x25519 println(f([]u8{len: 32, init: 9})!.hex()) }
E
w 14c_mval_bytes <<'E'
fn main() { mut a := mk(1)! f := a.bytes println(f()!.hex()) p := a.public_key()! g := p.bytes println(g()!.hex()) h := p.equal println(h(*p)) }
E
w 14d_mval_unsafe <<'E'
fn main() { mut a := mk(1)! f := unsafe { a.public_key } println(f()!.bytes()!.hex()) g := unsafe { a.x25519 } println(g([]u8{len: 32, init: 9})!.hex()) }
E
w 14e_mval_arg <<'E'
fn run(f fn () !&c.PublicKey) !string { return f()!.bytes()!.hex() }
fn main() { mut a := mk(1)! println(run(a.public_key)!) }
E
w 14f_mval_field <<'E'
struct H { f fn ([]u8) ![]u8 @[required] }
fn main() { mut a := mk(1)! h := H{f: a.x25519} println(h.f([]u8{len: 32, init: 9})!.hex()) }
E
w 15_mexpr_pub <<'E'
fn main() { mut a := mk(1)! f := c.PrivateKey.public_key println(f(mut a)!.bytes()!.hex()) }
E
w 15b_mexpr_x <<'E'
fn main() { mut a := mk(1)! f := c.PrivateKey.x25519 println(f(mut a, []u8{len: 32, init: 9})!.hex()) }
E
w 15c_mexpr_bytes <<'E'
fn main() { mut a := mk(1)! f := c.PrivateKey.bytes println(f(*a)!.hex()) g := c.PublicKey.bytes println(g(*a.public_key()!)!.hex()) }
E
w 15d_mexpr_nomut <<'E'
fn main() { mut a := mk(1)! f := c.PrivateKey.public_key println(f(a)!.bytes()!.hex()) }
E
w 16_generic <<'E'
fn show[T](k T) string { $if T is c.PrivateKey { return 'priv' } $else $if T is c.PublicKey { return 'pub' } $else { return 'other ' + T.name } }
fn showp[T](k &T) string { $if T is c.PrivateKey { return 'priv' } $else $if T is c.PublicKey { return 'pub' } $else { return 'other' } }
fn main() { mut a := mk(1)! println(show(*a)) println(show(*a.public_key()!)) println(show[c.PrivateKey](*a)) println(showp(a)) }
E
w 16b_generic_box <<'E'
struct Box[T] { v T }
fn (b Box[T]) get() T { return b.v }
fn pub_of(b Box[c.PublicKey]) string { return (b.v.bytes() or { [] }).hex() }
fn main() { mut a := mk(1)! b := Box[c.PublicKey]{v: *a.public_key()!} println(pub_of(b)) d := Box{v: *a.public_key()!} println(pub_of(d)) }
E
w 16c_generic_pick <<'E'
fn pick[T](x bool, a T, b T) T { return if x { a } else { b } }
fn f(p &c.PublicKey) !string { mut a := mk(1)! return pick(false, p, a.public_key()!).bytes()!.hex() }
fn main() { println(f(c.PublicKey.new_from_bytes([]u8{len: 32, init: 4})!)!) }
E
w 16d_comptime_fields <<'E'
struct H { k c.PublicKey n int }
fn main() { $for f in H.fields { $if f.typ is c.PublicKey { println('pk ' + f.name) } $else { println('no ' + f.name) } } }
E
w 16e_comptime_methods <<'E'
fn main() { $for m in c.PublicKey.methods { println(m.name) } $for f in c.SharedOpts.fields { println(f.name) } }
E
w 16f_generic_method_call <<'E'
fn enc[T](k T) !string { return k.bytes()!.hex() }
fn main() { mut a := mk(1)! println(enc(a)!) println(enc(a.public_key()!)!) println(enc[&c.PublicKey](a.public_key()!)!) }
E
w 17_deriv_iface <<'E'
fn main() { l := [c.Derivator(Rev{})] println(l[0].derive([u8(1), 2], c.DeriveOpts{})!) if l[0] is Rev { println('rev') } o := c.SharedOpts{} println(o.derivator.derive([u8(1), 2])!) mut p := c.SharedOpts{...o, should_derive: true} p.derivator = Rev{} println(p.derivator.derive([u8(1), 2])!) }
E
w 17b_implements <<'E'
struct D2 implements c.Derivator { n int }
fn (d D2) derive(sec []u8, opt c.DeriveOpts) ![]u8 { return sec.reverse() }
fn main() { mut a := mk(1)! mut b := mk(2)! println(c.derive_shared_secret(MUT a, b.public_key()!, c.SharedOpts{should_derive: true, derivator: D2{}})!.hex()) }
E
w 17c_deriv_ptr <<'E'
struct D3 { mut: n int }
fn (d &D3) derive(sec []u8, opt c.DeriveOpts) ![]u8 { return sec.reverse() }
fn main() { mut a := mk(1)! mut b := mk(2)! d := &D3{} println(c.derive_shared_secret(MUT a, b.public_key()!, should_derive: true, derivator: d, drv_opts: c.DeriveOpts{})!.hex()) }
E
w 18_option <<'E'
struct H { mut: k ?&c.PrivateKey p ?c.PublicKey }
fn main() { mut a := mk(1)! mut h := H{} h.k = a h.p = *a.public_key()! if mut k := h.k { println(k.public_key()!.bytes()!.hex()) } if p := h.p { println(p.bytes()!.hex()) } }
E
w 18b_option_ret <<'E'
fn f(x bool) ?&c.PublicKey { if x { return none } mut a := mk(1) or { return none } return a.public_key() or { none } }
fn main() { println(f(true) == none) if p := f(false) { println(p.bytes()!.hex()) } }
E
w 18c_option_direct <<'E'
fn f() !&c.PublicKey { mut a := mk(1)! return a.public_key() }
fn g() !&c.PrivateKey { return c.PrivateKey.new_from_seed([]u8{len: 32, init: 3}) }
fn main() { println(f()!.bytes()!.hex()) println(g()!.bytes()!.hex()) }
E
w 19_ifexpr <<'E'
fn f(x bool, p &c.PublicKey) !string { mut a := mk(1)! q := if x { p } else { a.public_key()! } return q.bytes()!.hex() }
fn g(x int, p &c.PublicKey) !string { mut a := mk(1)! q := match x { 1 { p } else { a.public_key()! } } return q.bytes()!.hex() }
fn main() { p := c.PublicKey.new_from_bytes([]u8{len: 32, init: 4})! println(f(true, p)!) println(f(false, p)!) println(g(1, p)!) println(g(2, p)!) }
E
w 19b_arr_mix <<'E'
fn f(p &c.PublicKey) !int { mut a := mk(1)! l := [p, a.public_key()!] m := [a.public_key()!, p] return l.len + m.len }
fn main() { println(f(c.PublicKey.new_from_bytes([]u8{len: 32, init: 4})!)!) }
E
w 19c_or_default <<'E'
fn f(p &c.PublicKey) !string { mut a := mk(1)! q := a.public_key() or { p } return q.bytes()!.hex() }
fn main() { println(f(c.PublicKey.new_from_bytes([]u8{len: 32, init: 4})!)!) }
E
w 20_assign <<'E'
fn main() { mut a := mk(1)! mut p := &c.PublicKey(unsafe { nil }) p = a.public_key()! println(p.bytes()!.hex()) mut v := *p v = *a.public_key()! println(v.bytes()!.hex()) }
E
w 20b_struct_fields <<'E'
struct Peer { mut: key &c.PrivateKey = unsafe { nil } val c.PrivateKey pk &c.PublicKey = unsafe { nil } }
fn main() { mut a := mk(1)! mut s := Peer{key: a, val: *a, pk: a.public_key()!} println(s.key.public_key()!.bytes()!.hex()) println(s.val.public_key()!.bytes()!.hex()) println(c.derive_shared_secret(MUT s.key, mk(2)!.public_key()!)!.hex()) println(c.derive_shared_secret(MUT s.val, mk(2)!.public_key()!)!.hex()) }
E
w 20c_value_key <<'E'
fn main() { a := mk(1)! mut b := mk(2)! mut v := *a println(c.derive_shared_secret(MUT v, *b.public_key()!)!.hex()) unsafe { v.free() } println(v.bytes() or { println(err) [] }) }
E
w 21_eq <<'E'
fn main() { mut a := mk(1)! p := a.public_key()! q := a.public_key()! println(*p == *q) println(p == q) println(*p in [*q]) println([*p] == [*q]) }
E
w 22_multi <<'E'
fn f() !(&c.PrivateKey, &c.PublicKey) { mut a := mk(1)! p := a.public_key()! return a, p }
fn g() !(&c.PrivateKey, &c.PublicKey) { mut a := mk(1)! return a, a.public_key()! }
fn main() { a, p := f()! println(a.bytes()!.len + p.bytes()!.len) _, q := g()! println(q.bytes()!.hex()) }
E
wr 23_selective <<'E'
import IMP { PrivateKey, PublicKey, SharedOpts, Derivator, DeriveOpts, derive_shared_secret, x25519 }
struct Rev {}
fn (r Rev) derive(sec []u8, opt DeriveOpts) ![]u8 { return sec.reverse() }
fn f(d Derivator, o SharedOpts, p &PublicKey) !string { return p.bytes()!.hex() }
fn main() { mut a := PrivateKey.new_from_seed([]u8{len: 32, init: 3})! mut b := PrivateKey.new_from_seed([]u8{len: 32, init: 4})! println(derive_shared_secret(MUT a, b.public_key()!)!.hex()) mut s := []u8{len: 32, init: 5} println(x25519(MUT s, []u8{len: 32, init: 9})!.hex()) println(f(Rev{}, SharedOpts{}, a.public_key()!)!) p := PublicKey.new_from_bytes([]u8{len: 32, init: 4})! println(p.equal(*p)) }
E
w 24_loop_mut <<'E'
fn main() { mut ks := [*mk(1)!, *mk(2)!] for mut k in ks { println(k.public_key()!.bytes()!.hex()) } mut m := {'a': *mk(1)!} for n, mut k in m { println(n + k.public_key()!.bytes()!.hex()) } }
E
w 25_cast <<'E'
fn main() { mut a := mk(1)! v := voidptr(a) mut k := unsafe { &c.PrivateKey(v) } println(k.public_key()!.bytes()!.hex()) println(sizeof(c.PrivateKey)) }
E
w 26_shared <<'E'
struct H { mut: k &c.PrivateKey = unsafe { nil } }
fn main() { shared h := H{k: mk(1)!} lock h { println(h.k.public_key()!.bytes()!.hex()) } }
E
w 27_closure <<'E'
fn main() { mut a := mk(1)! f := fn [mut a] () !string { return a.public_key()!.bytes()!.hex() } println(f()!) }
E
w 28_print <<'E'
fn main() { mut a := mk(1)! println(a.public_key()!) println(typeof(a).name) println(typeof(*a).name) println(c.SharedOpts{}) }
E
w 29_mutfn <<'E'
fn f(mut k c.PrivateKey, mut p c.PrivateKey) ![]u8 { return c.derive_shared_secret(MUT k, p.public_key()!)! }
fn main() { mut a := mk(1)! mut b := mk(2)! println(f(mut a, mut b)!.hex()) }
E
w 30_fixed <<'E'
fn main() { mut a := mk(1)! l := [a.public_key()!, a.public_key()!]! println(l.len) mut m := [2]&c.PublicKey{init: unsafe { nil }} m[0] = a.public_key()! println(m[0].bytes()!.hex()) }
E
w 31_embed_ptr_iface <<'E'
interface Keyish { bytes() ![]u8 }
struct S { c.PublicKey }
fn f(k Keyish) string { return (k.bytes() or { [] }).hex() }
fn main() { mut a := mk(1)! println(f(S{*a.public_key()!})) }
E
w 32_sum_opts_result <<'E'
type R = &c.PublicKey | string
fn f() !R { mut a := mk(1)! return a.public_key()! }
fn main() { r := f()! if r is &c.PublicKey { println(r.bytes()!.hex()) } else { println('s') } }
E
w 33_freed <<'E'
fn main() { mut a := mk(1)! mut b := mk(2)! p := b.public_key()! unsafe { a.free() } println((c.derive_shared_secret(MUT a, p) or { println(err) [] }).len) println((a.x25519(p.bytes()!) or { println(err) [] }).len) a.public_key() or { println(err) } println(c.derive_shared_secret(MUT b, p) or { println(err) [] }) unsafe { a.free() } }
E
w 34_errs <<'E'
fn main() { for n in [0, 31, 33, 64] { mut s := []u8{len: n, init: 5} println(c.x25519(MUT s, []u8{len: 32, init: 7}) or { println(err) [] }) mut t := []u8{len: 32, init: 5} println(c.x25519(MUT t, []u8{len: n, init: 7}) or { println(err) [] }) c.PrivateKey.new_from_seed([]u8{len: n}) or { println(err) } c.PublicKey.new_from_bytes([]u8{len: n}) or { println(err) } } mut z := []u8{len: 32} println(c.x25519(MUT z, []u8{len: 32, init: 7}) or { println(err) [] }) }
E
w 35_noinit <<'E'
fn main() { k := c.PrivateKey{} println(k.bytes() or { [] }) }
E
w 36_reassign_new <<'E'
fn main() { mut a := mk(1)! a = c.PrivateKey.new_from_seed([]u8{len: 32, init: 3})! println(a.bytes()!.hex()) mut l := []&c.PrivateKey{} l << c.PrivateKey.new()! println(l.len) }
E
w 37_return_new_chain <<'E'
fn main() { println(c.PrivateKey.new()!.bytes()!.len) println(c.PublicKey.new_from_bytes([]u8{len: 32, init: 4})!.bytes()!.hex()) }
E
ls | wc -l
