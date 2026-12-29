#!/usr/bin/env -S v

// rev 210 probe: runs `detect_cited_sections --rfc` on the test file of a vlang/v commit.
//
// trace: head file = `git show <head>:<path>`, base file = `git show <base>:<path>`; the detector
// runs as `v run detectors/detect_cited_sections.v --rfc <rfc> <head file> <base file>`. In the
// recorded run (head 73a48df3b4, base 18d83f6eea) line 1672 of the head file reads "RFC 9846 section
// 6.2 gives each alert a number", the claim word `number` is not in section 6.2, so the run flags it
// and exits 1. The same file with the two comment lines replaced by the corrected wording ("section 6
// gives the alert values in the AlertDescription enum") has no FLAG line. The wording "gives each
// alert its value" is flagged too: section 6 has `values` and not the word `value`. Since rev 210 round 1
// the detector also prints a `not checked:` line for each cite of another RFC and exits 1 for it, so
// the controls count the FLAG lines, not the exit code.
// controls: known-fail = the head file as committed (1 FLAG line, the line 1672 comment);
// known-pass = the corrected copy (0 FLAG lines, line 1672 ok); the base file alone as the target has
// no citation of section 6.2 and 0 FLAG lines.
//
// vlang's own later wording (commit 15b2494ab7, `lists each alert with its number`) is run too
// and is flagged for `number`.
// Since 2026-12-27 the detector under test is built from commit d0c8d43, not from the checkout,
// so a later change of the detector leaves the recorded run true. That commit is on the branch of
// rev 210, not on main; after a squash merge, fetch the head of that branch's pull request.
//
// Usage: v run a_run.vsh [--vlang <checkout>] [--rfc <rfc9846.txt>] [--out <folder>]
import os
import flag

const head_commit = '73a48df3b4'
const base_commit = '18d83f6eea'
const test_path = 'vlib/net/quic/tls13_server_handshake_test.v'
const detector_commit = 'd0c8d43'
const vlang_first = '\t// RFC 9846 section 6 lists each alert with its number; a QUIC CONNECTION_CLOSE carries it as'
const vlang_second = '\t// 0x0100 plus that number (RFC 9001 section 4.8).'
const corrected_first = '\t// RFC 9846 section 6 gives the alert values in the AlertDescription enum; a QUIC CONNECTION_CLOSE carries'
const corrected_second = '\t// it as 0x0100 plus that value (RFC 9001 section 4.8).'

fn show(vlang string, commit string) string {
	res := os.exec(['git', '-C', vlang, 'show', commit + ':' + test_path])
	if res.exit_code != 0 {
		eprintln('git show ${commit} failed: ${res.output}')
		exit(2)
	}
	return res.output
}

fn detect(detector string, rfc string, file string, base string) (int, string) {
	mut p := os.new_process(@VEXE)
	p.set_args(['run', detector, '--rfc', rfc, file, base])
	p.set_redirect_stdio()
	p.run()
	out := p.stdout_slurp() + p.stderr_slurp()
	p.wait()
	code := p.code
	p.close()
	return code, out
}

// flag_lines counts the lines of the detector's output that are a FLAG.
fn flag_lines(out string) int {
	return out.split_into_lines().filter(it.contains('| FLAG:')).len
}

fn main() {
	mut fp := flag.new_flag_parser(os.args)
	vlang := fp.string('vlang', 0, '/Users/gumpy/repo/vlang2/.claude/worktrees/quic-server-hello-alerts', 'a vlang/v checkout with both commits')
	rfc := fp.string('rfc', 0, '/private/tmp/claude-501/s/479681599718/scratchpad/rfc9846.txt', 'the text of RFC 9846')
	out_dir := fp.string('out', 0, os.temp_dir(), 'folder for the copies of the files')
	fp.finalize() or {
		eprintln(err)
		exit(2)
	}
	root := os.dir(os.dir(os.dir(os.dir(@FILE))))
	source := os.exec(['git', '-C', root, 'show',
		detector_commit + ':detectors/detect_cited_sections.v'])
	if source.exit_code != 0 {
		eprintln('git show failed: ${source.output}')
		exit(2)
	}
	detector := os.join_path(out_dir, 'rev210_detector.v')
	os.write_file(detector, source.output)!
	head := show(vlang, head_commit)
	base_text := show(vlang, base_commit)
	head_file := os.join_path(out_dir, 'rev210_head.v')
	base_file := os.join_path(out_dir, 'rev210_base.v')
	fixed_file := os.join_path(out_dir, 'rev210_fixed.v')
	os.write_file(head_file, head)!
	os.write_file(base_file, base_text)!
	mut lines := head.split_into_lines()
	mut replaced := 0
	for i, line in lines {
		if line.contains('RFC 9846 section 6.2 gives each alert a number') {
			lines[i] = corrected_first
			lines[i + 1] = corrected_second
			replaced++
		}
	}
	os.write_file(fixed_file, lines.join('\n') + '\n')!
	vlang_file := os.join_path(out_dir, 'rev210_vlang.v')
	vlang_text := lines.join('\n').replace(corrected_first, vlang_first).replace(corrected_second,
		vlang_second)
	os.write_file(vlang_file, vlang_text + '\n')!
	println('comment lines replaced in the corrected copy: ${replaced}')
	for label, file in {
		'head (committed)': head_file
		'reworded':         fixed_file
		'vlang 15b2494ab7': vlang_file
	} {
		code, out := detect(detector, rfc, file, base_file)
		println('--- ${label}: exit ${code}, FLAG lines: ${flag_lines(out)}')
		print(out)
	}
	code, out := detect(detector, rfc, base_file, '')
	println('--- base alone: exit ${code}, FLAG lines: ${flag_lines(out)}')
	print(out)
}
