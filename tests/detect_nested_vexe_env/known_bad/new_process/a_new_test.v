module m

import os

fn test_build() {
	mut p := os.new_process(@VEXE)
	p.set_args(['version'])
	p.wait()
}
