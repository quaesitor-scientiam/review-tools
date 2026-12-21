// free() on an Hmac that was not made by new_hmac.
import crypto.hmac
import crypto.sha256

fn main() {
	mut m := hmac.Hmac[&sha256.Digest]{}
	unsafe { m.free() }
	println('zero value: no crash')
}
