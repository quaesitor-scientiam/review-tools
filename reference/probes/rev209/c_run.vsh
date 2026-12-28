#!/usr/bin/env -S v

// rev 209 probe: the forms a real RFC text holds that the rev 209 detector (commit a25934e) did not
// handle, listed from the text with the commands of the rule, then the old and the current
// detector on the fixtures of three of them.
//
// trace: the census text `census_sample` has one line that ends in a hyphen (`a list of pre-`),
// one column-0 line that is no numbered heading (`Author's Address`) and one page-break header
// (`RFC 9846 ... March 2026`), so the census must print 1, 1 and 1. On the fixture
// `rfc_hyphen_quote_good` the old detector flags a quote that is in the text (the quote is broken
// at `pre-` and `shared`), the current one prints ok; on `rfc_unnumbered_heading_ends_section_bad`
// the old one prints ok for a word that stands under `Author's Address`, the current one flags it.
// controls: known-pass = the census of the sample prints 1 1 1 and the fixture `rfc_cites_ok` exits
// 0 on both detectors; known-fail = the old detector exits 1 on `rfc_hyphen_quote_good`, which is
// a known_good fixture, so the row shows the old build failing where the current one passes.
//
// Since 2026-12-27 the detector under test is built from commit d0c8d43, not from the checkout,
// so a later change of the detector leaves the recorded run true.
//
// Usage: v run c_run.vsh [--rfc <rfc text>] [--old-commit a25934e] [--out <folder>]
import os
import flag

const census_sample = "Request for Comments: 9999\n\n1.  One\n\n   a list of pre-\nshared labels.\n\nRFC 9999   Sample   March 2026\n\nAuthor's Address\n\n   Someone\n"

const cases = [
	'known_good/rfc_cites_ok',
	'known_good/rfc_hyphen_quote_good',
	'known_bad/rfc_unnumbered_heading_ends_section_bad',
	'known_bad/rfc_prose_wrapped_bad',
]

// is_numbered says whether a line starts like `1.  Title` or `A.1.  Title`.
fn is_numbered(line string) bool {
	head := line.all_before(' ')
	return head.ends_with('.') && head.len > 1 && (head[0].is_digit() || head[0].is_capital())
}

// census prints, for a text, the number of lines that end in a hyphen, of column-0 lines that
// start with a capital letter and are no numbered heading, and of page-break header lines.
fn census(label string, text string) {
	mut hyphen := 0
	mut column0 := []string{}
	mut headers := 0
	for line in text.split_into_lines() {
		if line.ends_with('-') {
			hyphen++
		}
		if line.len > 0 && line[0].is_capital() && !is_numbered(line) && !line.starts_with('RFC ')
			&& !line.starts_with('Request for') && line.len <= 40 && !line.contains('.') {
			column0 << line
		}
		if line.starts_with('RFC ') && line.contains('  ') {
			headers++
		}
	}
	println('census ${label}: hyphen-ended lines ${hyphen}, column-0 unnumbered lines ${column0.len}, page headers ${headers}')
	mut seen := map[string]bool{}
	mut shown := 0
	for c in column0 {
		if c !in seen && shown < 6 {
			seen[c] = true
			shown++
			println('    column-0: ${c}')
		}
	}
}

fn build(source string, exe string) {
	res := os.exec([@VEXE, '-o', exe, source])
	if res.exit_code != 0 {
		eprintln('build of ${source} failed: ${res.output}')
		exit(2)
	}
}

// run_in runs a detector built at `exe` in the fixture folder with the fixture's own arguments.
fn run_in(exe string, dir string) (int, string) {
	args := os.read_lines(os.join_path(dir, 'args')) or { []string{} }
	mut p := os.new_process(exe)
	p.set_work_folder(dir)
	p.set_args(args)
	p.set_redirect_stdio()
	p.run()
	out := p.stdout_slurp() + p.stderr_slurp()
	p.wait()
	code := p.code
	p.close()
	return code, out
}

fn main() {
	mut fp := flag.new_flag_parser(os.args)
	rfc_path := fp.string('rfc', 0, '/private/tmp/claude-501/s/479681599718/scratchpad/rfc9846.txt',
		'the RFC text to list the forms of')
	old_commit := fp.string('old-commit', 0, 'a25934e', 'the commit of the detector before the round')
	out_dir := fp.string('out', 0, os.temp_dir(), 'folder for the builds')
	fp.finalize() or {
		eprintln(err)
		exit(2)
	}
	census('sample', census_sample)
	census('RFC 9846', os.read_file(rfc_path)!)
	root := os.dir(os.dir(os.dir(os.dir(@FILE))))
	new_text := os.exec(['git', '-C', root, 'show', 'd0c8d43:detectors/detect_cited_sections.v'])
	if new_text.exit_code != 0 {
		eprintln('git show failed: ${new_text.output}')
		exit(2)
	}
	new_src := os.join_path(out_dir, 'new_detect_cited_sections.v')
	os.write_file(new_src, new_text.output)!
	old_text := os.exec(['git', '-C', root, 'show', '${old_commit}:detectors/detect_cited_sections.v'])
	if old_text.exit_code != 0 {
		eprintln('git show failed: ${old_text.output}')
		exit(2)
	}
	old_src := os.join_path(out_dir, 'old197_detect_cited_sections.v')
	os.write_file(old_src, old_text.output)!
	old_exe := os.join_path(out_dir, 'old197_det')
	new_exe := os.join_path(out_dir, 'new197_det')
	build(old_src, old_exe)
	build(new_src, new_exe)
	for c in cases {
		case_dir := os.join_path(root, 'tests', 'detect_cited_sections', c)
		println('=== ${c}')
		for label, exe in {
			'old (${old_commit})': old_exe
			'current':             new_exe
		} {
			code, out := run_in(exe, case_dir)
			println('--- ${label}: exit ${code}')
			print(out)
		}
	}
}
