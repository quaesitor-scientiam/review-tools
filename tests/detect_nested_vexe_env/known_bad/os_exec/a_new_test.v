module m

import os

fn test_build() {
	r := os.exec([@VEXE, '-b', 'fastc', 'x.v'])
	assert r.exit_code == 0
}
