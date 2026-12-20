module quic

struct Entry {
	seq int
}

struct Frame {
	seq             int
	retire_prior_to int
}

// The struct parameter is on a line of its own: the signature has to be read to its end.
fn handle_frame(entries []Entry,
	f Frame,
	mut retired []int) {
	for e in entries {
		if e.seq == f.seq {
			return
		}
	}
	retired << f.retire_prior_to
}
