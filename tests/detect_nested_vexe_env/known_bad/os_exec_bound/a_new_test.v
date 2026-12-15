module m

import os

const vexe = @VEXE

fn test_build() {
	r := os.exec([vexe, '-b', 'fastc', 'x.v'])
	assert r.exit_code == 0
}
