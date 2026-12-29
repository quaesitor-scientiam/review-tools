// Probe for rev 215: the size V gives a struct without fields, per C compiler. It imports nothing,
// so it builds with compilers that cannot build the module whose test expected a number.
// Built once per compiler: `v -cc <gcc|clang|tcc|msvc> -no-retry-compilation -o <exe> empty_struct_size_probe.v`.
// trace: NoBytes has no field; V writes sizeof(T) as C sizeof, so the C compiler's layout decides.
// controls: must be 8 under every compiler = sizeof(f64); must differ from it = sizeof(NoBytes).
struct NoBytes {}

fn size_of[T]() int {
	return int(sizeof(T))
}

fn main() {
	println('control sizeof(f64)=${size_of[f64]()}')
	println('sizeof(NoBytes) direct=${int(sizeof(NoBytes))} generic=${size_of[NoBytes]()}')
}
