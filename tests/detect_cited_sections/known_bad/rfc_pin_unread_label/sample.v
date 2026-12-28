// RFC 9846 section 6.2 says error alerts are fatal: «one two three four».
fn a() {}
// RFC 9846 section 6.2 says error alerts are fatal. See “yes” now.
fn b() {}
// See “yes” now. RFC 9846 section 6.2 says error alerts are fatal.
fn c() {}
// RFC 9846 section 6.2 says error alerts are fatal: ‘one two three four’.
fn d() {}
// RFC 9846 section 6.2 says error alerts are fatal and the peer’s answer isn’t “no”.
fn e() {}
// An open “ mark.
fn f() {}
// Four words: “one two three four”.
fn g() {}
// An apostrophe ’ alone and „a low one two” here.
fn h() {}
// «first one two three» and «second one two three».
