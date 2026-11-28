module m

import v.cmdexec

fn test_sibling() {
	r := cmdexec.run_in_merged_with_env(@VEXE, ['version'], {
		'VFLAGS':  ''
		'VOSARGS': ''
	})
	assert r.exit_code == 0
}
