module m

import v.cmdexec

fn test_cc() {
	r := cmdexec.run('cc', ['--version'])
	assert r.exit_code == 0
}
