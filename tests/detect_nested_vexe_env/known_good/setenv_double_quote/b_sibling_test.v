module m

import os

fn testsuite_begin() {
	os.setenv("VFLAGS", "", true)
}

fn test_sibling() {
	assert true
}
