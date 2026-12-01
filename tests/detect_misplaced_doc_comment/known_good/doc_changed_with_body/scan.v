module scan

// callee gives the last name.
fn callee(names []string) string {
	return names[names.len - 1]
}
