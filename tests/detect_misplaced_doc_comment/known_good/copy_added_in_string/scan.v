module scan

// f gives one.
fn f() int {
	return 1
}

const src = '
// f gives one.
fn f() int {
	return 3
}
'
