#!/usr/bin/env -S v

// rev 209 probe: inputs that detect_cited_sections --rfc of the old commit exits 0 on, run on the
// old detector and the pinned one (below), and the first version rule run on what it dropped.
//
// trace: input `block` is a block comment whose quote stands on a line without a leading `*`. The
// old reader takes comment lines by their first characters, so the line is no comment: 0 checks,
// exit 0. The new one reads comments with V's scanner and flags the quote: exit 1.
// controls: known-pass = `clean` (a true cite) exits 0 on both builds; known-fail = `plain` (a
// false quote on one `//` line) exits 1 on both builds.
//
// Since 2026-12-27 the detector under test is built from commit d0c8d43, not from the checkout,
// so a later change of the detector leaves the recorded run true.
//
// Usage: v run f_run.vsh [--old 09d3c1b]
import os
import flag

const rfc_text = 'Request for Comments: 9846\n\n6.  Alert Protocol\n\n   Legal alerts.\n\n6.1.  Closure Alerts\n\n   The closure alerts are used to indicate orderly closure.\n\n6.2.  Error Alerts\n\n   Error alerts are fatal and the connection ends at once.\n'

const cite = 'RFC 9846 section 6.2 says error alerts are fatal'

const inputs = [
	['clean', '// ${cite}.\n'],
	['plain', '// ${cite}: "zebras are very very fatal".\n'],
	['block', '/* ${cite}.\n   It also says "zebras are very very fatal".\n*/\n'],
	['vstring', 'a := \'x " y\' // "zebras are very very fatal"\n'],
	['curly', '// RFC 9846 section 6.2 says “error alerts use the fatal key”.\n'],
	['short', '// ${cite}: "never fatal".\n'],
	['list', '// ${cite}, see section 6.2 and 9.9.\n'],
	['slash', '// ${cite}, see sections 6.2/9.9.\n'],
	['commas', '// ${cite}, see section 6.2, 9.9 and 8.8.\n'],
	['plural', '// RFCs 9846 and 5246 define it.\n'],
	['two', '// RFC 9846 section 6.1 and section 6.2: "The closure alerts are used to indicate".\n'],
	['carried',
		'// RFC 9846 section 6.1 says the closure alerts. Section 6.2 says "Error alerts are fatal and".\n'],
	// What the /vreview pass of the uncommitted tree found in the first second look.
	['apostrophe', '// the text says ‘a peer’s key must be ten always’ here.\n'],
	['middle', '// It says “One is here. Two is one. Three is here” today.\n'],
	['other',
		'// RFC 9846 section 6.2\nfn a() {}\n\n// RFC 9846 section 6.2 says "Error alerts are fatal and".\n'],
	// Left out on purpose: a text quoted with U+2019 alone is not listed.
	['u2019', '// It says ’one two three four’ here.\n'],
	['latin1', '// caf\xe9 \xe9\xe9\xe9\xe9 RFC 9846 section 6.2 “key” \xff\xfe\xfd.\n'],
]

// The shapes the first version rule quieted although they are no TLS version.
const version_shapes = ['and PSK 4.2.11 too', 'in TLS, 7.1 too', 'with TLS 1.3 and 7.1 too',
	'and HTTP 6.1 too']

// The body of the first version rule: any word of two capitals or more, `RFC` excepted.
const broad_body = "fn is_version(text string, at int) bool {
	mut start := at
	for {
		mut i := start
		for i > 0 && text[i - 1] in [` `, `-`, `/`, `,`] {
			i--
		}
		mut from := i
		for from > 0 && (is_word_byte(text[from - 1]) || text[from - 1] == `.`) {
			from--
		}
		word := text[from..i]
		if word in ['and', 'or'] || (word.contains('.') && word[0].is_digit()) {
			start = from
			continue
		}
		return word.len >= 2 && word != 'RFC' && word.bytes().all(it.is_capital())
	}
	return false
}
"

fn must(cmd []string) string {
	r := os.exec(cmd)
	if r.exit_code != 0 {
		eprintln('${cmd.join(' ')}: ${r.output}')
		exit(2)
	}
	return r.output
}

fn run(bin string, tmp string, name string) string {
	mut args := [bin, '--rfc', os.join_path(tmp, 'rfc.txt'), os.join_path(tmp, name)]
	before := os.join_path(tmp, name.all_before_last('.v') + '_base.v')
	if os.exists(before) {
		args << before
	}
	r := os.exec(args)
	rows := r.output.split_into_lines().filter(it.starts_with('  [') || it.starts_with('RESULT'))
	return 'exit ${r.exit_code}\n${rows.join('\n')}'
}

// fn_text is the source of the function `name` of `src`, to its closing brace in column 1.
fn fn_text(src string, name string) string {
	from := src.index('\nfn ${name}(') or { panic('no function ${name}') }
	to := src.index_after('\n}\n', from) or { panic('no end of ${name}') }
	return src[from..to + 3] + '\n'
}

mut fp := flag.new_flag_parser(os.args)
old := fp.string('old', 0, '09d3c1b', 'commit of the old detector')
fp.finalize()!
root := os.dir(os.dir(os.dir(os.dir(os.real_path(@FILE)))))
rel := 'detectors/detect_cited_sections.v'
tmp := os.join_path(os.vtmp_dir(), 'rev209_probe_${os.getpid()}')
os.mkdir_all(tmp)!
os.write_file(os.join_path(tmp, 'rfc.txt'), rfc_text)!
new_src := must(['git', '-C', root, 'show', 'd0c8d43:${rel}'])
from := new_src.index('// protocol_names are') or { panic('no start of the version rule') }
to := new_src.index('// lone_letter gives') or { panic('no end of the version rule') }
sources := {
	'old':   must(['git', '-C', root, 'show', '${old}:${rel}'])
	'new':   new_src
	// ends_a_word calls version_major, which stands in the part the variant replaces
	'broad': new_src[..from] + broad_body + '\n' + fn_text(new_src, 'version_major') + new_src[to..]
}
for name, src in sources {
	file := os.join_path(tmp, '${name}.v')
	os.write_file(file, src)!
	must(['v', '-o', os.join_path(tmp, '${name}_bin'), file])
}
// The text of `carried` before the change: the same sentences under another RFC.
os.write_file(os.join_path(tmp, 'carried_base.v'),
	'// RFC 5246 section 6.1 says the closure alerts. Section 6.2 says "Error alerts are fatal and".\n')!
os.write_file(os.join_path(tmp, 'middle_base.v'),
	'// It says “One is here. Two is zero. Three is here” today.\n')!
for input in inputs {
	os.write_file(os.join_path(tmp, '${input[0]}.v'), input[1])!
	for name in ['old', 'new'] {
		println('== ${input[0]} ${name}: ${run(os.join_path(tmp, '${name}_bin'), tmp, '${input[0]}.v')}')
	}
}
for i, shape in version_shapes {
	file := 'version${i}.v'
	os.write_file(os.join_path(tmp, file), '// ${cite} ${shape}.\n')!
	for name in ['broad', 'new'] {
		println('== "${shape}" ${name}: ${run(os.join_path(tmp, '${name}_bin'), tmp, file)}')
	}
}
// A plugin root quoted with backslashes, as the line of the rev 209 bullet had it.
println('== backslash quotes reach the program: ' +
	must(['bash', '-c', r'printf %s \"/plugin\"/detectors/x.v']))
os.rmdir_all(tmp)!
