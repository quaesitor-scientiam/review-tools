module scan

fn other() {}

// callee gives the first name.
fn callee(names []string) string {
	return names[0]
}
