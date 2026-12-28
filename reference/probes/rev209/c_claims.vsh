#!/usr/bin/env -S v

// rev 209 probe, second part: five one-line comments run through the detector of rev 209 (commit
// 2115557) and through the detector of commit d0c8d43, with the text of RFC 9846.
//
// trace: the line `// RFC 9846 section 6.2 lists the zebra alerts.` has the claim verb `lists`
// (a stop word, not checked) and the words `zebra` and `alerts`; section 6.2 has `alerts` and not
// `zebra`, so both detectors print FLAG with `zebra` and exit 1.
// controls: known-pass = `lists the error alerts` exits 0 on both detectors; known-fail = the
// `zebra` line exits 1 on both. The two zebra forms with a bracket and with `and` exit 0 on the
// detector of rev 209 and 1 on that one.
//
// Usage: v run c_claims.vsh [--rfc <rfc text>] [--old-commit 2115557]
import os
import flag

const lines = [
	'// RFC 9846 section 6.2 lists the error alerts.',
	'// RFC 9846 section 6.2 lists the zebra alerts.',
	'// RFC 9846 section 6.2 (Error Alerts) says zebras are fatal.',
	'// zebra alerts are in RFC 9846 section 6.2 and fatal.',
	'// RFC 9846 section 6.2 defines nature.',
]

fn build(src string, out string) {
	r := os.exec(['v', '-o', out, src])
	if r.exit_code != 0 {
		eprintln(r.output)
		exit(2)
	}
}

fn run(exe string, rfc string, file string) string {
	r := os.exec([exe, '--rfc', rfc, file])
	mut row := ''
	for l in r.output.split_into_lines() {
		if l.trim_space().starts_with('[1]') {
			row = l.trim_space()
		}
	}
	return 'exit ${r.exit_code}: ${row}'
}

fn main() {
	mut fp := flag.new_flag_parser(os.args)
	rfc := fp.string('rfc', 0, '/private/tmp/claude-501/s/479681599718/scratchpad/rfc9846.txt', 'text of RFC 9846')
	old_commit := fp.string('old-commit', 0, '2115557', 'commit of the rev 209 detector')
	work := os.join_path(os.temp_dir(), 'rev209_claims_${os.getpid()}')
	os.mkdir_all(work)!
	defer {
		os.rmdir_all(work) or {}
	}
	old_src := os.join_path(work, 'old_detect.v')
	r := os.exec(['git', 'show', '${old_commit}:detectors/detect_cited_sections.v'])
	os.write_file(old_src, r.output)!
	build(old_src, os.join_path(work, 'old'))
	pinned := os.exec(['git', 'show', 'd0c8d43:detectors/detect_cited_sections.v'])
	if pinned.exit_code != 0 {
		eprintln(pinned.output)
		exit(2)
	}
	new_src := os.join_path(work, 'new_detect.v')
	os.write_file(new_src, pinned.output)!
	build(new_src, os.join_path(work, 'new'))
	for i, line in lines {
		f := os.join_path(work, 'line${i}.v')
		os.write_file(f, line + '\n')!
		println(line)
		println('  rev 209: ${run(os.join_path(work, 'old'), rfc, f)}')
		println('  now:     ${run(os.join_path(work, 'new'), rfc, f)}')
	}
}
