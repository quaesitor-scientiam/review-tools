module m

// merge puts the parts in one array.
@[direct_array_access]
fn merge() int {
	return 2
}

// `build` is the graph.
pub fn build() int {
	return merge()
}

// spill writes the buffer.
fn (mut o Out) spill() {}

// See the C library.
fn C.rename(&char, &char) int

// See the JS library.
fn JS.alert(string)

// A test says what it shows.
fn test_merge() {}

fn no_doc() {}

// sha256_sum hashes it.
fn sha256_sum() {}

// solo
fn solo() {}

@[inline]
fn no_doc_attr() {}

// A typo in a header line.
fn  x() {}

// tail ends the file.
fn tail