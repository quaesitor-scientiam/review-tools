module m

import os
import v.cmdexec

fn test_build() {
	os.setenv('VFLAGS', '-b js', true)
	r := cmdexec.run(@VEXE, ['version'])
	assert r.exit_code == 0
}
