module s

import strings

const sep = ', '

fn join(mut sb strings.Builder, items []string) {
	mut line := ''
	for it in items {
		line += it + sep
	}
	sb.writeln('[')
	sb.writeln(line)
	sb.writeln(']')
}
