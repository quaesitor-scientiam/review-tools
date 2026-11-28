module m

import os
import v.cmdexec

fn test_build() {
	mut compiler := os.getenv('VEXE')
	r := cmdexec.run_with_timeout(compiler, ['version'], 60)
	assert r.exit_code == 0
}
