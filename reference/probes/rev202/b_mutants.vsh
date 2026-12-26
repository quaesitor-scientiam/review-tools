#!/usr/bin/env -S v

// rev 202 probe: plants each wrong version of `detect_cited_sections.v` listed in `b_mutants.tsv`
// (name, a tab, a `perl -0pi -e` expression) in a scratch copy of the tree and runs the fixtures
// of the detector there. A mutant is KILLED when at least one fixture fails.
//
// trace: the row `exit_unchecked` replaces `if flagged == 0 && unchecked == 0 {` by
// `if flagged == 0 {`, so a run that skipped a cite exits 0; the fixture `rfc_cite_other_rfc_not_checked`
// expects exit 1 and fails, so the row prints "KILLED" and names it.
// controls: known-pass = the unchanged detector (row `pristine`) prints 0 failed; known-fail = the row
// `exit_unchecked` prints failures. A row whose expression changes nothing prints NO CHANGE.
//
// Usage: v run b_mutants.vsh [--out <folder>]
import os
import flag

fn run_suite() (int, string) {
	res := os.exec(['timeout', '-k', '10', '300', @VEXE, 'tests/run_fixtures.vsh',
		'detect_cited_sections'])
	return res.exit_code, res.output
}

fn main() {
	mut fp := flag.new_flag_parser(os.args)
	out_dir := fp.string('out', 0, os.temp_dir(), 'folder for the scratch copy of the tree')
	fp.finalize() or {
		eprintln(err)
		exit(2)
	}
	here := os.dir(@FILE)
	root := os.dir(os.dir(os.dir(here)))
	tree := os.join_path(out_dir, 'rev202_mutant_tree')
	os.rmdir_all(tree) or {}
	os.mkdir_all(os.join_path(tree, 'tests'))!
	os.mkdir_all(os.join_path(tree, 'detectors'))!
	os.cp(os.join_path(root, 'tests', 'run_fixtures.vsh'), os.join_path(tree, 'tests', 'run_fixtures.vsh'))!
	os.cp_all(os.join_path(root, 'tests', 'detect_cited_sections'), os.join_path(tree, 'tests',
		'detect_cited_sections'), true)!
	pristine := os.read_file(os.join_path(root, 'detectors', 'detect_cited_sections.v'))!
	target := os.join_path(tree, 'detectors', 'detect_cited_sections.v')
	mut rows := ['pristine\t-']
	rows << os.read_lines(os.join_path(here, 'b_mutants.tsv'))!
	os.chdir(tree)!
	for row in rows {
		if row == '' {
			continue
		}
		name := row.all_before('\t')
		expr := row.all_after('\t')
		os.write_file(target, pristine)!
		if expr != '-' {
			res := os.exec(['perl', '-0pi', '-e', expr, target])
			if res.exit_code != 0 {
				println('${name}: perl failed: ${res.output}')
				continue
			}
			if os.read_file(target)! == pristine {
				println('${name}: NO CHANGE')
				continue
			}
		}
		code, out := run_suite()
		mut failed := []string{}
		mut summary := ''
		for line in out.split_into_lines() {
			if line.starts_with('  - ') {
				failed << line['  - detect_cited_sections/'.len..].all_before(' [')
			}
			if line.starts_with('=== fixtures:') {
				summary = line
			}
		}
		verdict := if expr == '-' {
			'control'
		} else if failed.len > 0 || code != 0 {
			'KILLED'
		} else {
			'SURVIVED'
		}
		println('${name}: ${verdict} (${summary}) ${failed.join(' ')}')
	}
}
