// What a fixed array alias prints, and whether it equals itself, when only a
// generic function boxes it. Built with -gc none: with the collector, the C build
// of the branch base fails.
interface Any {}

type Three = [3]int

fn box[T](x T) Any {
	return Any(x)
}

fn main() {
	a := Three([3, 5, 7]!)
	println(box(a))
	println('equal to itself: ${box(a) == box(a)}')
}
