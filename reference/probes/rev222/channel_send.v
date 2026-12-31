// What a value that only a channel send boxes reads as. The send and the receive
// are in one generic function, so no other line records the type.
interface Any {}

struct Sent {
	a int
}

fn through_send[T](x T) Any {
	ch := chan Any{cap: 1}
	ch <- x
	return <-ch
}

fn main() {
	println('struct: ${through_send(Sent{7})}')
	println('array: ${through_send([u16(1), 2])}')
}
