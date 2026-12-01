module scan

// callee resolves a call to the first function of that name; the call reaches each copy
// through variants_of.
fn callee(names []string) ?string {
	if names.len != 1 {
		return none
	}
	return names[0]
}
