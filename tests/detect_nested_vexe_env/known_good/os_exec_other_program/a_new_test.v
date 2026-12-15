module m

import os

fn test_status() {
	r := os.exec(['git', 'status'])
	assert r.exit_code == 0
}
