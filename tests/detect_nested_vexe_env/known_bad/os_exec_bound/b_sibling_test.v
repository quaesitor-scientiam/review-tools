module m

import os

fn testsuite_begin() {
	os.unsetenv('VFLAGS')
}

fn test_sibling() {
	assert true
}
