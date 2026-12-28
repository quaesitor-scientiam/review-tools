#!/usr/bin/env -S v

// rev 210 probe: the detector of rev 210 (commit a25934e) and the detector after the adversarial
// round, on the fixtures that show each finding.
//
// trace: for the fixture `rfc_colon_form_bad` (sample `// RFC 9846 section 6.2: zebra quokka
// numbers.`, section 6.1 in its rfc.txt has none of those words) the old detector reads no word
// behind the colon and prints "ok (words found; the claim itself is read by a human)" with exit 0;
// the new one prints "FLAG: the section has not the word(s) zebra, quokka, numbers" with exit 1.
// For `rfc_header_spaces_after_number` (`Request for Comments: 9846` then spaces and a name, as
// xml2rfc writes it) the old detector with its `.all_before(' ')` removed reads the name as part of
// the number and prints "RESULT: 0 check(s) against RFC 9846   Huawei, none flagged."; the new one
// reads the first word and prints the one check.
// controls: known-pass = the fixture `rfc_cite_forms_good` (every form of a cite with true words)
// exits 0 on both detectors; known-fail = `rfc_colon_form_bad` exits 0 on the old and 1 on the new.
//
// Since 2026-12-27 the detector under test is built from commit d0c8d43, not from the checkout,
// so a later change of the detector leaves the recorded run true.
//
// Usage: v run b_run.vsh [--old-commit a25934e] [--out <folder>]
import os
import flag

const cases = [
	'known_bad/rfc_colon_form_bad',
	'known_bad/rfc_claim_before_paren_bad',
	'known_bad/rfc_cite_other_rfc_not_checked',
	'known_bad/rfc_odd_quote_marks_not_checked',
	'known_good/rfc_header_spaces_after_number',
	'known_good/rfc_cite_forms_good',
]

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
	old_commit := fp.string('old-commit', 0, 'a25934e', 'the commit of the detector before the round')
	out_dir := fp.string('out', 0, os.temp_dir(), 'folder for the builds')
	fp.finalize() or {
		eprintln(err)
		exit(2)
	}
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
	old_src := os.join_path(out_dir, 'old_detect_cited_sections.v')
	os.write_file(old_src, old_text.output)!
	// the old detector without `.all_before(' ')`: the planted wrong version of the name line
	nofirst_src := os.join_path(out_dir, 'old_nofirst_detect_cited_sections.v')
	nofirst := old_text.output.replace(".trim_space().all_before(' ')", '.trim_space()')
	if nofirst == old_text.output {
		eprintln('the planted version did not change the old detector')
		exit(2)
	}
	os.write_file(nofirst_src, nofirst)!
	old_exe := os.join_path(out_dir, 'old_det')
	nofirst_exe := os.join_path(out_dir, 'old_nofirst_det')
	new_exe := os.join_path(out_dir, 'new_det')
	build(old_src, old_exe)
	build(nofirst_src, nofirst_exe)
	build(new_src, new_exe)
	for c in cases {
		case_dir := os.join_path(root, 'tests', 'detect_cited_sections', c)
		println('=== ${c}')
		println('sample:')
		for line in os.read_lines(os.join_path(case_dir, 'sample.v')) or { []string{} } {
			println('    ${line}')
		}
		for label, exe in {
			'old (${old_commit})':                          old_exe
			"old (${old_commit}) without .all_before(' ')": nofirst_exe
			'new':                                          new_exe
		} {
			if label.contains('without') && !c.contains('header') {
				continue
			}
			code, out := run_in(exe, case_dir)
			println('--- ${label}: exit ${code}')
			print(out)
		}
	}
}
