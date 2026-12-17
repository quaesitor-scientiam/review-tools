#!/bin/bash
# trace: name=01_basic -> $D/01_basic.vt holds `import IMP as c`; run.sh turns IMP into x.crypto.curve25519 (old) or crypto.x25519 (new) and `MUT ` into `mut ` or nothing
# controls: 01_basic must pass in all three variants; 00_bad must fail in all three
D=$HOME/pr5/t2
rm -rf $D; mkdir -p $D; cd $D
P='import IMP as c
fn mk(n u8) !&c.PrivateKey { return c.PrivateKey.new_from_seed([]u8{len: 32, init: u8(index) + n})! }
struct Rev {}
fn (r Rev) derive(sec []u8, opt c.DeriveOpts) ![]u8 { return sec.reverse() }
fn hx(b []u8) string { return b.hex() }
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
w 06_sum_val <<'E'
type Kk = c.PrivateKey | c.PublicKey
fn d(k Kk) string { return match k { c.PrivateKey { 'priv' } c.PublicKey { 'pub' } } }
fn main() {
 mut a := mk(1)!
 println(d(Kk(*a)))
 println(d(Kk(*a.public_key()!)))
}
E
w 06b_sum_ptr <<'E'
type Kk = &c.PrivateKey | &c.PublicKey
fn d(k Kk) string { return match k { &c.PrivateKey { 'priv' } &c.PublicKey { 'pub' } } }
fn main() {
 mut a := mk(1)!
 println(d(Kk(a)))
 println(d(Kk(a.public_key()!)))
}
E
w 06c_sum_opts <<'E'
type Kk = c.SharedOpts | int
fn main() {
 k := Kk(c.SharedOpts{should_derive: true})
 if k is c.SharedOpts { println(k.should_derive) }
}
E
w 06d_sum_iface <<'E'
type Kk = c.Derivator | int
fn main() {
 k := Kk(c.Derivator(Rev{}))
 if k is c.Derivator { println('der') }
}
E
w 06e_sum_drvopts <<'E'
type Kk = c.DeriveOpts | int
fn f(k Kk) string { return match k { c.DeriveOpts { 'do' } int { 'int' } } }
fn main() { println(f(Kk(c.DeriveOpts{}))) }
E
w 07c_iface_bytes <<'E'
interface Bb { bytes() ![]u8 }
fn f(p Bb) string { return hx(p.bytes() or { []u8{} }) }
fn main() {
 mut a := mk(1)!
 println(f(a))
 println(f(a.public_key()!))
}
E
w 07c2_iface_is <<'E'
interface Bb { bytes() ![]u8 }
fn f(p Bb) string {
 if p is c.PrivateKey { return 'priv' }
 if p is c.PublicKey { return 'pub' }
 return 'other' }
fn main() {
 mut a := mk(1)!
 println(f(a))
 println(f(a.public_key()!))
}
E
w 07c3_iface_match <<'E'
interface Bb { bytes() ![]u8 }
fn f(p Bb) string {
 return match p { c.PrivateKey { 'priv' } c.PublicKey { 'pub' } else { 'other' } } }
fn main() {
 mut a := mk(1)!
 println(f(a))
 println(f(a.public_key()!))
 println(f(*a))
}
E
w 07e_iface_free <<'E'
interface Fr { mut: free() }
fn main() {
 mut a := mk(1)!
 mut f := Fr(a)
 unsafe { f.free() }
 println(a.bytes() or { println(err)
 []u8{} })
}
E
w 07f_iface_param_mut <<'E'
interface Agree { agree(mut k c.PrivateKey, p &c.PublicKey) ![]u8 }
struct Ag {}
fn (a Ag) agree(mut k c.PrivateKey, p &c.PublicKey) ![]u8 { return c.derive_shared_secret(MUT k, p)! }
fn main() {
 mut a := mk(1)!
 mut b := mk(2)!
 g := Agree(Ag{})
 println(hx(g.agree(mut a, b.public_key()!)!))
}
E
w 07g_iface_ret_impl_both <<'E'
interface PubKeyer { mut: public_key() !&c.PublicKey }
struct Mine { mut: k &c.PrivateKey }
fn (mut m Mine) public_key() !&c.PublicKey { return m.k.public_key()! }
fn main() {
 mut p := PubKeyer(Mine{k: mk(1)!})
 println(hx(p.public_key()!.bytes()!))
}
E
w 08_arrays <<'E'
fn main() {
 mut a := mk(1)!
 mut l := []&c.PublicKey{}
 l << a.public_key()!
 m := [a.public_key()!, a.public_key()!]
 l << m
 println(l.len)
 mut v := []c.PublicKey{}
 v << *a.public_key()!
 println(hx(v[0].bytes()!))
}
E
w 08e_array_lit_ret <<'E'
fn two() ![]&c.PublicKey {
 mut a := mk(1)!
 return [a.public_key()!, c.PublicKey.new_from_bytes([]u8{len: 32, init: 4})!] }
struct Hh { l []&c.PublicKey }
fn main() {
 println(two()!.len)
 mut a := mk(1)!
 h := Hh{l: [a.public_key()!]}
 println(h.l.len)
 mut z := []&c.PublicKey{}
 z = [a.public_key()!]
 println(z.len)
}
E
w 12_alias_val_lone <<'E'
type MyK = c.PrivateKey
fn main() {
 a := mk(1)!
 mut k := MyK(*a)
 p := k.public_key()!
 b := p.bytes()!
 println(hx(b))
}
E
w 12_alias_val_chain2 <<'E'
type MyK = c.PrivateKey
fn main() {
 a := mk(1)!
 mut k := MyK(*a)
 println(hx(k.public_key()!.bytes()!))
}
E
w 12_alias_val_chain3 <<'E'
type MyK = c.PrivateKey
fn main() {
 a := mk(1)!
 mut k := MyK(*a)
 println(k.bytes()!.hex())
 s := k.bytes()!.len
 println(s)
}
E
w 12b_alias_static <<'E'
type MyK = c.PrivateKey
fn main() {
 k := MyK.new_from_seed([]u8{len: 32, init: 3})!
 println(hx(k.bytes()!))
}
E
w 12c_alias_ptr <<'E'
type MyK = &c.PrivateKey
fn main() {
 a := mk(1)!
 mut k := MyK(a)
 println(hx(k.bytes()!))
 q := k.public_key()!
 println(hx(q.bytes()!))
}
E
w 12d_alias_ptr_pub <<'E'
type MyP = &c.PublicKey
fn main() {
 mut a := mk(1)!
 p := MyP(a.public_key()!)
 b := p.bytes()!
 println(hx(b))
}
E
w 12e_alias_param <<'E'
type MyP = c.PublicKey
fn f(p MyP) string { return hx(p.bytes() or { []u8{} }) }
fn g(p &MyP) string { return hx(p.bytes() or { []u8{} }) }
fn main() {
 mut a := mk(1)!
 println(f(*a.public_key()!))
 println(g(a.public_key()!))
}
E
w 12e2_alias_or_hex <<'E'
type MyP = c.PublicKey
fn f(p MyP) string { return (p.bytes() or { []u8{} }).hex() }
fn main() {
 mut a := mk(1)!
 println(f(*a.public_key()!))
}
E
w 12j_alias_opts_field <<'E'
type MyO = c.SharedOpts
fn main() {
 mut o := MyO{should_derive: true}
 o.derivator = Rev{}
 println(o.should_derive)
 println(o.derivator.derive([u8(1), 2])!.hex())
}
E
w 12k_alias_drv_impl <<'E'
type MyD = c.DeriveOpts
struct Dd {}
fn (d Dd) derive(sec []u8, opt MyD) ![]u8 { return sec.reverse() }
fn main() {
 o := c.SharedOpts{should_derive: true, derivator: Dd{}}
 println(o.derivator.derive([u8(1), 2])!.hex())
}
E
w 16_generic_infer <<'E'
fn name[T](k T) string { return T.name }
fn main() {
 mut a := mk(1)!
 p := a.public_key()!
 println(name(*p).all_after_last('.'))
 println(name(p).all_after_last('.'))
}
E
w 16b_generic_box <<'E'
struct Box[T] { v T }
fn pub_of(b Box[&c.PublicKey]) string { return hx(b.v.bytes() or { []u8{} }) }
fn main() {
 mut a := mk(1)!
 b := Box[&c.PublicKey]{v: a.public_key()!}
 println(pub_of(b))
}
E
w 16b2_generic_box_infer <<'E'
struct Box[T] { v T }
fn pub_of(b Box[&c.PublicKey]) string { return hx(b.v.bytes() or { []u8{} }) }
fn main() {
 mut a := mk(1)!
 d := Box{v: a.public_key()!}
 println(pub_of(d))
}
E
w 16b3_generic_fn_box <<'E'
struct Box[T] { v T }
fn boxed[T](v T) Box[T] { return Box[T]{v: v} }
fn main() {
 mut a := mk(1)!
 d := boxed(a.public_key()!)
 mut l := []Box[&c.PublicKey]{}
 l << d
 println(l.len)
}
E
w 16c_generic_pick <<'E'
fn pick[T](x bool, a T, b T) T { return if x { a } else { b } }
fn f(p &c.PublicKey) !string {
 mut a := mk(1)!
 q := pick(false, p, a.public_key()!)
 return hx(q.bytes()!) }
fn main() { println(f(c.PublicKey.new_from_bytes([]u8{len: 32, init: 4})!)!) }
E
w 16d_comptime_fields <<'E'
struct Hh {
 k c.PublicKey
 p &c.PublicKey
 o c.SharedOpts
 d c.Derivator = Rev{}
 n int }
fn main() {
 $for f in Hh.fields {
  $if f.typ is c.PublicKey { println('pk ' + f.name) } $else $if f.typ is &c.PublicKey { println('ppk ' + f.name) } $else $if f.typ is c.SharedOpts { println('opts ' + f.name) } $else $if f.typ is c.Derivator { println('der ' + f.name) } $else { println('no ' + f.name) }
 } }
E
w 16d2_comptime_kind <<'E'
struct Hh {
 k c.PublicKey
 d c.Derivator = Rev{}
 n int }
fn kind[T](v T) string { $if T is $struct { return 'struct' } $else $if T is $interface { return 'interface' } $else $if T is $alias { return 'alias' } $else { return 'other' } }
fn main() {
 $for f in Hh.fields {
  $if f.typ is $struct { println('struct ' + f.name) } $else $if f.typ is $interface { println('iface ' + f.name) } $else { println('no ' + f.name) }
  println(f.is_alias)
  println(f.is_struct)
 }
 mut a := mk(1)!
 println(kind(*a))
 println(kind[c.PrivateKey](*a))
}
E
w 16e_comptime_methods <<'E'
fn main() {
 $for m in c.PublicKey.methods { println(m.name) }
 $for m in c.PrivateKey.methods { println(m.name) }
 $for f in c.SharedOpts.fields { println(f.name) }
}
E
w 17_deriv_iface <<'E'
fn main() {
 l := [c.Derivator(Rev{})]
 println(l[0].derive([u8(1), 2], c.DeriveOpts{})!)
 if l[0] is Rev { println('rev') }
 o := c.SharedOpts{}
 println(o.derivator.derive([u8(1), 2])!)
 mut p := c.SharedOpts{...o, should_derive: true}
 p.derivator = Rev{}
 println(p.derivator.derive([u8(1), 2])!)
}
E
w 17b_implements <<'E'
struct Dd implements c.Derivator { n int }
fn (d Dd) derive(sec []u8, opt c.DeriveOpts) ![]u8 { return sec.reverse() }
fn main() { println(Dd{}.derive([u8(1), 2])!.hex()) }
E
w 17d_deriv_smart <<'E'
fn kind(d c.Derivator) string {
 match d { Rev { return 'rev' } else { return 'other' } } }
fn main() {
 println(kind(Rev{}))
 o := c.SharedOpts{}
 println(kind(o.derivator))
 x := c.Derivator(Rev{})
 if x is Rev { println('is') }
 r := x as Rev
 println(hx(r.derive([u8(1), 2])!))
}
E
w 17e_deriv_fnfield <<'E'
struct Cfg { d c.Derivator = Rev{} o c.SharedOpts }
fn main() {
 g := Cfg{}
 println(hx(g.d.derive([u8(1), 2])!))
 println(hx(Cfg{o: c.SharedOpts{derivator: g.d}}.o.derivator.derive([u8(1), 2])!))
 mut l := []c.Derivator{}
 l << Rev{}
 l << g.d
 println(l.len)
 m := map[string]c.Derivator{}
 println(m.len)
}
E
w 17f_deriv_custom_iface_conv <<'E'
interface Wide { derive(sec []u8, opt c.DeriveOpts) ![]u8 }
fn f(d Wide) c.Derivator { return d }
fn main() { println(hx(f(Rev{}).derive([u8(1), 2])!)) }
E
w 20b_struct_fields <<'E'
struct Peer {
 mut: key &c.PrivateKey = unsafe { nil }
 val c.PrivateKey
 pk &c.PublicKey = unsafe { nil } }
fn main() {
 mut a := mk(1)!
 mut b := mk(2)!
 mut s := Peer{key: a, val: *a, pk: a.public_key()!}
 println(hx(s.key.public_key()!.bytes()!))
 println(hx(s.val.public_key()!.bytes()!))
 println(hx(c.derive_shared_secret(MUT s.key, b.public_key()!)!))
 println(hx(c.derive_shared_secret(MUT s.val, b.public_key()!)!))
}
E
w 20c_value_key <<'E'
fn main() {
 a := mk(1)!
 mut b := mk(2)!
 mut v := *a
 println(hx(c.derive_shared_secret(MUT v, *b.public_key()!)!))
 unsafe { v.free() }
 println(v.bytes() or { println(err)
  []u8{} })
}
E
w 20d_embedded_struct_mutarg <<'E'
struct Ss { c.PrivateKey }
fn main() {
 a := mk(1)!
 mut b := mk(2)!
 mut s := Ss{PrivateKey: *a}
 println(hx(c.derive_shared_secret(MUT s.PrivateKey, b.public_key()!)!))
 p := s.PrivateKey.public_key()!
 println(hx(p.bytes()!))
}
E
w 20e_embed_lone <<'E'
struct Ss { c.PrivateKey }
fn main() {
 a := mk(1)!
 mut s := Ss{PrivateKey: *a}
 p := s.public_key()!
 println(hx(p.bytes()!))
 q := s.x25519([]u8{len: 32, init: 9})!
 println(hx(q))
 println(s.equal(*a))
 unsafe { s.free() }
 println('freed')
}
E
w 20f_embed_pub_lone <<'E'
struct Ss { c.PublicKey }
fn main() {
 mut a := mk(1)!
 s := Ss{PublicKey: *a.public_key()!}
 q := s.bytes()!
 println(hx(q))
 println(s.equal(*a.public_key()!))
}
E
w 20g_embed_drvopts <<'E'
struct Oo {
 c.DeriveOpts
 info string }
struct Dd {}
fn (d Dd) derive(sec []u8, opt c.DeriveOpts) ![]u8 { return sec.reverse() }
fn main() {
 o := Oo{info: 'x'}
 println(o.info)
 println(hx(Dd{}.derive([u8(1), 2], o.DeriveOpts)!))
}
E
w 20h_embed_sharedopts_params <<'E'
@[params]
struct Oo {
 c.SharedOpts
 info string }
fn run(mut a c.PrivateKey, p c.PublicKey, o Oo) !string { return o.info + hx(c.derive_shared_secret(MUT a, p, o.SharedOpts)!) }
fn main() {
 mut a := mk(1)!
 mut b := mk(2)!
 println(run(mut a, *b.public_key()!, info: 'i', should_derive: true, derivator: Rev{})!)
 println(hx(c.derive_shared_secret(MUT a, b.public_key()!, c.SharedOpts{should_derive: true})!))
}
E
w 32_sum_result <<'E'
type Rr = &c.PublicKey | string
fn f() !Rr {
 mut a := mk(1)!
 return a.public_key()! }
fn main() {
 r := f()!
 if r is &c.PublicKey { println('pk') } else { println('s') }
}
E
w 33_freed <<'E'
fn main() {
 mut a := mk(1)!
 mut b := mk(2)!
 p := b.public_key()!
 unsafe { a.free() }
 if _ := c.derive_shared_secret(MUT a, p) { println('BAD') } else { println(err) }
 if _ := a.x25519(p.bytes()!) { println('BAD') } else { println(err) }
 if _ := a.public_key() { println('BAD') } else { println(err) }
 if _ := c.derive_shared_secret(MUT b, p) { println('BAD') } else { println(err) }
 unsafe { a.free() }
}
E
w 34_errs <<'E'
fn main() {
 for n in [0, 31, 33, 64] {
  mut s := []u8{len: n, init: 5}
  if r := c.x25519(MUT s, []u8{len: 32, init: 7}) { println(r.len) } else { println(err) }
  mut t := []u8{len: 32, init: 5}
  if r := c.x25519(MUT t, []u8{len: n, init: 7}) { println(r.len) } else { println(err) }
  c.PrivateKey.new_from_seed([]u8{len: n}) or { println(err) }
  c.PublicKey.new_from_bytes([]u8{len: n}) or { println(err) }
 }
 mut z := []u8{len: 32}
 if r := c.x25519(MUT z, []u8{len: 32, init: 7}) { println(r.len) } else { println(err) }
}
E
w 34b_alias_args <<'E'
fn main() {
 mut s := []u8{len: 32, init: 5}
 if r := c.x25519(MUT s, s) { println(hx(r)) } else { println(err) }
 mut u := []u8{len: 64, init: u8(index)}
 mut v := u[8..40]
 println(hx(c.x25519(MUT v, u[..32])!))
 println(hx(u))
}
E
w 38_thread_arr_x <<'E'
fn main() {
 mut a := mk(1)!
 mut t := []thread ![]u8{}
 t << spawn a.x25519([]u8{len: 32, init: 9})
 r := t.wait()!
 println(hx(r[0]))
}
E
w 38b_thread_arr_typed <<'E'
fn main() {
 mut a := mk(1)!
 mut t := []thread !&c.PublicKey{}
 t << spawn fn [mut a] () !&c.PublicKey { return a.public_key()! }()
 println(t.wait()!.len)
}
E
w 38c_thread_arr_lit <<'E'
fn main() {
 mut a := mk(1)!
 t := [spawn a.public_key(), spawn a.public_key()]
 println(t.wait()!.len)
}
E
w 38d_thread_param <<'E'
fn j(t thread !&c.PublicKey) !string { return hx(t.wait()!.bytes()!) }
fn main() {
 mut a := mk(1)!
 println(j(spawn a.public_key())!)
}
E
w 39_fn_ret_fntype <<'E'
type Gen = fn () !&c.PrivateKey
type Sd = fn (b []u8) !&c.PrivateKey
type Pp = fn (b []u8) !&c.PublicKey
struct Hh { g Gen = c.PrivateKey.new }
fn main() {
 h := Hh{}
 println(h.g()!.bytes()!.len)
 s := Sd(c.PrivateKey.new_from_seed)
 println(s([]u8{len: 32, init: 3})!.bytes()!.len)
 m := {'a': Pp(c.PublicKey.new_from_bytes)}
 println(m.len)
}
E
w 39b_method_iface_static <<'E'
fn main() {
 f := c.PrivateKey.equal
 a := mk(1)!
 println(f(*a, *a))
 g := c.PublicKey.equal
 p := c.PublicKey.new_from_bytes([]u8{len: 32, init: 4})!
 println(g(*p, *p))
}
E
w 40_str_type <<'E'
fn main() {
 a := mk(1)!
 println(typeof[c.PrivateKey]().name)
 println(a.str().contains('curve25519'))
 println(typeof(a).idx == typeof[&c.PrivateKey]().idx)
}
E
w 41_option_chain <<'E'
struct Hh { mut: k ?&c.PrivateKey }
fn (mut h Hh) get() !&c.PublicKey {
 mut k := h.k or { return error('none') }
 return k.public_key()! }
fn main() {
 mut h := Hh{k: mk(1)!}
 println(hx(h.get()!.bytes()!))
}
E
w 42_eq_mix <<'E'
fn same(p &c.PublicKey, l []&c.PublicKey) !bool {
 mut a := mk(1)!
 q := a.public_key()!
 return *p == *q && p.equal(q) && l[0].equal(q) }
fn main() {
 mut a := mk(1)!
 println(same(a.public_key()!, [a.public_key()!])!)
}
E
w 43_mut_param_assign <<'E'
fn fill(mut p c.PublicKey) ! {
 mut a := mk(1)!
 p = *a.public_key()! }
fn swap(mut l []&c.PublicKey) ! {
 mut a := mk(2)!
 l[0] = a.public_key()! }
fn main() {
 mut a := mk(3)!
 mut p := *a.public_key()!
 fill(mut p)!
 println(hx(p.bytes()!))
 mut l := [a.public_key()!]
 swap(mut l)!
 println(hx(l[0].bytes()!))
}
E
w 44_nonmut_holder <<'E'
struct Hh { k &c.PrivateKey }
fn (h &Hh) id() !string {
 mut k := unsafe { h.k }
 return hx(k.public_key()!.bytes()!) }
fn main() {
 h := Hh{k: mk(1)!}
 println(h.id()!)
}
E
w 45_filter_sort <<'E'
fn main() {
 mut ks := []&c.PrivateKey{}
 for i in 1 .. 4 { ks << mk(u8(i))! }
 mut ps := ks.map(fn (k &c.PrivateKey) &c.PublicKey {
  mut q := unsafe { k }
  return q.public_key() or { panic(err) } })
 println(ps.filter(it.bytes() or { []u8{} }.len == 32).len)
 println(ps.any(it.equal(*ps[0])))
}
E
ls | wc -l
