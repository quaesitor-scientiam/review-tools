// Writes the programs of one list (programs1.txt, programs2.txt or programs3.txt) to a new folder,
// one `<name>.vt` each, and prints how many files are there.
// trace: `=== 01_basic` in the list -> <folder>/01_basic.vt holds the text under `=== (head)`, an
//        empty line, and the lines up to the next `=== `. What ran the files turned IMP into
//        x.crypto.curve25519 (old) or crypto.x25519 (new) and `MUT ` into `mut ` or nothing.
// controls: 01_basic must pass in all three variants; 00_bad must fail in all three
// Usage: v mk.vsh <list file> <folder>      (the folder must not be there yet)
// Converted from mk.sh, mk2.sh and mk3.sh, which held the programs of list 1, 2 and 3.
import os

const mark = '=== '
// A program under a name that ends in this is written as it stands, with no head before it.
const alone = ' (no head)'

// fail ends the run with exit 2 after a line on stderr.
@[noreturn]
fn fail(why string) {
	eprintln('mk: ${why}')
	exit(2)
}

if os.args.len != 3 {
	fail('usage: v mk.vsh <list file> <folder>')
}
text := os.read_file(os.args[1]) or { fail('cannot read ${os.args[1]}: ${err}') }
folder := os.args[2]
if os.exists(folder) {
	fail('${folder} is there already')
}
sections := ('\n' + text).split('\n' + mark)
if sections[0].trim_space() != '' || sections.len < 3 || !sections[1].starts_with('(head)\n') {
	fail('${os.args[1]} does not start with `${mark}(head)` and a program')
}
head := sections[1].all_after_first('\n')
os.mkdir_all(folder) or { fail('cannot make ${folder}: ${err}') }
for i, section in sections[2..] {
	title := section.all_before('\n')
	mut body := section.all_after_first('\n')
	// The split took the newline before each mark; the last program still has its own.
	if i < sections.len - 3 {
		body += '\n'
	}
	path := os.join_path(folder, title.all_before(alone) + '.vt')
	start := if title.ends_with(alone) { '' } else { head + '\n\n' }
	os.write_file(path, start + body) or { fail('cannot write ${path}: ${err}') }
}
files := os.ls(folder) or { fail('cannot list ${folder}: ${err}') }
println(files.len)
