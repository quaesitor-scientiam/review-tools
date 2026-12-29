// RFC 9846 section 6.2 detecting party.
fn a() {}
// RFC 9846 section 6.2 zebra.
fn b() {}
// Said "detecting party sends a message to its peer" ok.
fn c() {}
// Said "the server MUST close the connection at once" bad.
