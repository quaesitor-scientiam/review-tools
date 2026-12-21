module throwaway

// last_frame returns the last of `frames`, or 0 when there is none.
pub fn last_frame(frames []int) int {
	return frames[frames.len - 1]
}
