module gen

fn (mut g Gen) directive(d string) {
	mut c := d
	pre := c.starts_with('preinclude ')
	if pre {
		c = 'include ' + c['preinclude '.len..]
	}
	if pre {
		c += ' ' + pre_tag
	}
	if c.contains('atomic.h') {
		g.out.writeln('#define inline __attribute((weak)) inline')
		g.out.writeln('#${c}')
		g.out.writeln('#undef inline')
		return
	}
	g.out.writeln('#${c}')
}
