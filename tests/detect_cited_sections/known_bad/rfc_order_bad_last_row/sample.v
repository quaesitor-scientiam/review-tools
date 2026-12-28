// RFC 9846 section 6.2 is detecting party.
fn a() {}
// RFC 9846 section 6.2 is zebra.
fn b() {}
// Said "detecting party sends a message to its peer" ok.
fn c() {}
// Said "the server MUST close the connection at once" bad.
