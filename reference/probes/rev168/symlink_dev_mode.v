// Probe for rev 168: whether this machine, not elevated, with Developer Mode on, creates file
// symbolic links, with and without SYMBOLIC_LINK_FLAG_ALLOW_UNPRIVILEGED_CREATE (2).
// It was meant to show the privilege error for flags 0; on this build both calls succeed, so it
// shows instead that a review machine with Developer Mode never meets the failure (claims.md).
// trace: flags 2 -> CreateSymbolicLinkW(link_unpriv, origin, 2) -> nonzero -> prints ok
// controls: flags 2 must print ok here (Developer Mode is on); flags 0 was expected to print
// the privilege error and printed ok, so it is not a control on this machine
import os

fn try_link(origin string, link string, flags u32) string {
	wl := link.to_wide()
	wo := origin.to_wide()
	ok := C.CreateSymbolicLinkW(wl, wo, flags)
	code := C.GetLastError()
	unsafe {
		free(wl)
		free(wo)
	}
	if ok != 0 {
		return 'ok'
	}
	return '${code}'
}

fn main() {
	folder := os.join_path(os.vtmp_dir(), 'rev168_probe_${os.getpid()}')
	os.mkdir_all(folder)!
	defer { os.rmdir_all(folder) or {} }
	origin := os.join_path(folder, 'origin.txt')
	os.write_file(origin, 'x')!
	println('CreateSymbolicLinkW flags=2 (unprivileged allowed): ${try_link(origin,
		os.join_path(folder, 'link_unpriv'), 2)}')
	println('CreateSymbolicLinkW flags=0 (needs SeCreateSymbolicLinkPrivilege): ${try_link(origin,
		os.join_path(folder, 'link_plain'), 0)}')
}
