module m

import os
import v.cmdexec

fn testsuite_begin() {
	os.unsetenv('VFLAGS')
}

fn test_build() {
	r := cmdexec.run(@VEXE, ['version'])
	assert r.exit_code == 0
}
