module m

import os

const vexe = os.quoted_path(@VEXE)

fn test_build() {
	res := os.execute('${vexe} -b fastc x.v')
	assert res.exit_code == 0
}
