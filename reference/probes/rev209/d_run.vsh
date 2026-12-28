#!/usr/bin/env -S v

// rev 209 probe: the pair of ids `6.1` and `6.10` run through the detector with the text of a
// small RFC (the fixture rfc_prefix_number_bad: it has heading 6.10 and no heading 6.1), and the
// fixtures named for a prefix at commit a25934e and now.
//
// trace: the one-line comment `// RFC 9846 section 6.1 closure.` cites 6.1; the text has 6.10 and
// no 6.1, so the detector prints FLAG `no heading 6.1 in the file` (exit 1). The comment
// `// RFC 9846 section 6.10 is zebra quokka.` cites 6.10, whose text has `zebra` and `quokka`, so
// it prints ok (exit 0). `section 6.1 and 6.2` prints a row for 6.1
// and lists 6.2 as not checked.
// controls: known-pass = the 6.10 comment exits 0; known-fail = the 6.1 comment exits 1.
//
// Since 2026-12-27 the detector under test is built from commit d0c8d43, not from the checkout,
// so a later change of the detector leaves the recorded run true.
//
// Usage: v run d_run.vsh [--rfc <rfc text>] [--old-commit a25934e]
import os
import flag

const lines = [
	'// RFC 9846 section 6.1 closure.',
	'// RFC 9846 section 6.10 is zebra quokka.',
	'// RFC 9846 section 6.1 and 6.2 closure.',
]

fn main() {
	mut fp := flag.new_flag_parser(os.args)
	rfc := fp.string('rfc', 0, 'tests/detect_cited_sections/known_bad/rfc_prefix_number_bad/rfc.txt', 'text of the small RFC')
	old_commit := fp.string('old-commit', 0, 'a25934e', 'commit whose fixtures are listed')
	work := os.join_path(os.temp_dir(), 'rev209_probe_${os.getpid()}')
	os.mkdir_all(work)!
	defer {
		os.rmdir_all(work) or {}
	}
	exe := os.join_path(work, 'det')
	pinned := os.exec(['git', 'show', 'd0c8d43:detectors/detect_cited_sections.v'])
	if pinned.exit_code != 0 {
		eprintln(pinned.output)
		exit(2)
	}
	src := os.join_path(work, 'det.v')
	os.write_file(src, pinned.output)!
	b := os.exec(['v', '-o', exe, src])
	if b.exit_code != 0 {
		eprintln(b.output)
		exit(2)
	}
	for i, line in lines {
		f := os.join_path(work, 'line${i}.v')
		os.write_file(f, line + '\n')!
		r := os.exec([exe, '--rfc', rfc, f])
		println(line)
		println('  exit ${r.exit_code}')
		for l in r.output.split_into_lines() {
			if l.trim_space().starts_with('[') {
				println('  ${l.trim_space()}')
			}
		}
	}
	for rev in [old_commit, 'd0c8d43'] {
		t := os.exec(['git', 'ls-tree', '-r', '--name-only', rev, 'tests/detect_cited_sections'])
		mut names := []string{}
		for l in t.output.split_into_lines() {
			if l.to_lower().contains('prefix') && l.ends_with('/sample.v') {
				names << l.all_before_last('/').all_after_last('/')
			}
		}
		println('fixtures named for a prefix at ${rev}: ${names.len} ${names}')
	}
}
