// Assembles the instructions of a list with GNU as and prints `n|text` for each line `as` takes:
// n is its line in the list and text is what objdump reads back.
// trace: the list holds `nop`, `shl foo bar, 5`, `xor ebx, ebx`. The first pass refuses a.s line 3
//        (line 1 is the syntax directive), so b.s has `# bad` there, `L1: nop` and
//        `L3: xor ebx, ebx`; objdump's line after `<L1>:` gives `1|nop`, the one after `<L3>:`
//        gives `3|xor    %ebx,%ebx`.
// controls: nop and xor lines must decode as such; the count of printed lines + refused lines must
//           equal the input
// Usage: v sweep_encode.vsh <list file>      (the list `sweep_list.vsh` prints)
// Converted from sweep_encode.sh. Needs GNU as, objdump and timeout.
import os

// fail ends the run with exit 2 after a line on stderr.
@[noreturn]
fn fail(why string) {
	eprintln('sweep_encode: ${why}')
	exit(2)
}

// refused_lines returns the line numbers of `file` that the messages of `as` call an error, each
// once. A message of `as` is `<file>:<line>: Error: <why>`.
fn refused_lines(file string, messages string) map[int]bool {
	mut bad := map[int]bool{}
	for line in messages.split_into_lines() {
		if !line.starts_with('${file}:') {
			continue
		}
		rest := line[file.len + 1..]
		number := rest.all_before(':')
		if rest[number.len..].starts_with(': Error') {
			bad[number.int()] = true
		}
	}
	return bad
}

// label_number returns the n of a line `<address> <Ln>:` of objdump's listing, or '' for any
// other line.
fn label_number(line string) string {
	if !line.contains(' <L') || !line.ends_with('>:') {
		return ''
	}
	return line.all_after(' <L').all_before('>:')
}

// encode assembles `list` in the current folder and prints the result.
fn encode(list []string) ! {
	os.write_file('a.s', '.intel_syntax noprefix\n' + list.join('\n') + '\n')!
	first := os.exec(['timeout', '60', 'as', 'a.s', '-o', 'a.o'])
	bad := refused_lines('a.s', first.output)
	mut second := ['.intel_syntax noprefix']
	for i, instruction in list {
		// Line 1 of a.s is the directive, so the list's line i + 1 is line i + 2 there.
		second << if bad[i + 2] { '# bad' } else { 'L${i + 1}: ${instruction}' }
	}
	os.write_file('b.s', second.join('\n') + '\n')!
	assembled := os.exec(['timeout', '60', 'as', 'b.s', '-o', 'b.o'])
	errors := assembled.output.split_into_lines().filter(it.contains('Error')).len
	println('second pass errors ${errors}, refused ${bad.len}')
	if assembled.exit_code != 0 {
		return error('the second pass failed: ${assembled.output}')
	}
	listing := os.exec(['objdump', '-d', '--no-show-raw-insn', 'b.o'])
	if listing.exit_code != 0 {
		return error('objdump failed: ${listing.output}')
	}
	mut n := ''
	for line in listing.output.split_into_lines() {
		label := label_number(line)
		if label != '' {
			n = label
		} else if n != '' && line.starts_with(' ') {
			println('${n}|${line.all_after_first(':').trim_left(' \t')}')
			n = ''
		}
	}
}

if os.args.len != 2 {
	fail('usage: v sweep_encode.vsh <list file>')
}
for tool in ['timeout', 'as', 'objdump'] {
	os.find_abs_path_of_executable(tool) or { fail('${tool} is not on PATH') }
}
list := os.read_lines(os.args[1]) or { fail('cannot read ${os.args[1]}: ${err}') }
work := os.join_path(os.vtmp_dir(), 'sweep_encode_${os.getpid()}')
os.mkdir_all(work) or { fail('cannot make ${work}: ${err}') }
os.chdir(work) or { fail('cannot enter ${work}: ${err}') }
mut why := ''
encode(list) or { why = err.msg() }
os.chdir(os.dir(work)) or {}
os.rmdir_all(work) or { eprintln('sweep_encode: ${work} stays: ${err}') }
if why != '' {
	fail(why)
}
