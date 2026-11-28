module m

import v.cmdexec

fn test_build() {
	r := cmdexec.run(@VEXE, ['-b', 'fastc'])
	assert r.exit_code == 0
}
