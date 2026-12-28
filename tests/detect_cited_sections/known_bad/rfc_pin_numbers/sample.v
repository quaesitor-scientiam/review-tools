// RFC 9846 section 6.2, 9.9 or 8.8 to 7.7 through 5.5 – 4.4/3.3 & A.1 are alerts.
fn a() {}
// RFC 9846 section 6.2 says error alerts are fatal. See section 6.2 and sections 6.1 and 2.
fn b() {}
// TLS 1.1 is old. RFC 9846 section 6.2 says error alerts are fatal. TLS 1.2 is old.
fn c() {}
// RFC 9846 section 6.2 says error alerts are fatal with TLS 1.3 and v1.4 and x.5.6 and 1.3.
fn d() {}
// RFCs 9846, 5246 and 100 are cited. RFC 9846, 32 bytes. RFC 9846 / 7.5 bytes.
fn e() {}
// Appendices B.1 and C.2 and §§ 6.1 and 9.1 and sec. 6.1 & 9.2 and appendix D.3 or E.4.
fn f() {}
// RFC 9846 section 6.2, section 9.3 are alerts. Sections 9 and 10.
