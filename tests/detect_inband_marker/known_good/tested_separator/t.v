module t

import strings

fn words(mut sb strings.Builder, a string, b string) {
	mut line := a
	line += ' ' + b
	if line.contains(' ') && b != '' {
		sb.writeln('<')
		sb.writeln(line)
		sb.writeln('>')
	}
}
