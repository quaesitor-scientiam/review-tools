module n

import strings

fn pick(mut out strings.Builder, lines []string, ok bool) {
	for line in lines {
		if line.contains('/* keep */') && ok {
			out.writeln(line)
		}
	}
}
