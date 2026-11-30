module m

fn cmd(mut out []string, base string) {
	mut c := base
	c += ' --verbose'
	out << 'run'
	out << c
	out << 'done'
}
