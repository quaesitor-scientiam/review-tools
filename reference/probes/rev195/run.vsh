#!/usr/bin/env -S v

// rev 195 probe: runs `detect_cited_sections --rfc` on the test file of a vlang/v commit.
//
// trace: head file = `git show <head>:<path>`, base file = `git show <base>:<path>`; the detector
// runs as `v run detectors/detect_cited_sections.v --rfc <rfc> <head file> <base file>`. In the
// recorded run (head 73a48df3b4, base 18d83f6eea) line 1672 of the head file reads "RFC 9846 section
// 6.2 gives each alert a number", the claim word `number` is not in section 6.2, so the run flags it
// and exits 1. The same file with the two comment lines replaced by the corrected wording ("section 6
// gives each alert its value in the AlertDescription enum") exits 0.
// controls: known-fail = the head file as committed (exit 1, one FLAG line); known-pass = the
// corrected copy (exit 0, one ok line); the base file alone as the target has no citation of
// section 6.2 and exits 0.
//
// Usage: v run run.vsh [--vlang <checkout>] [--rfc <rfc9846.txt>] [--out <folder>]
import os
import flag

const head_commit = '73a48df3b4'
const base_commit = '18d83f6eea'
const test_path = 'vlib/net/quic/tls13_server_handshake_test.v'
const corrected_first = '\t// RFC 9846 section 6 gives each alert its value in the AlertDescription enum; a QUIC CONNECTION_CLOSE carries'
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

fn main() {
	mut fp := flag.new_flag_parser(os.args)
	vlang := fp.string('vlang', 0, '/Users/gumpy/repo/vlang2/.claude/worktrees/quic-server-hello-alerts', 'a vlang/v checkout with both commits')
	rfc := fp.string('rfc', 0, '/private/tmp/claude-501/s/479681599718/scratchpad/rfc9846.txt', 'the text of RFC 9846')
	out_dir := fp.string('out', 0, os.temp_dir(), 'folder for the copies of the files')
	fp.finalize() or {
		eprintln(err)
		exit(2)
	}
	detector := os.join_path(os.dir(os.dir(os.dir(os.dir(@FILE)))), 'detectors', 'detect_cited_sections.v')
	head := show(vlang, head_commit)
	base_text := show(vlang, base_commit)
	head_file := os.join_path(out_dir, 'rev195_head.v')
	base_file := os.join_path(out_dir, 'rev195_base.v')
	fixed_file := os.join_path(out_dir, 'rev195_fixed.v')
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
	println('comment lines replaced in the corrected copy: ${replaced}')
	for label, file in {
		'head (committed)': head_file
		'corrected':        fixed_file
	} {
		code, out := detect(detector, rfc, file, base_file)
		println('--- ${label}: exit ${code}')
		print(out)
	}
	code, out := detect(detector, rfc, base_file, '')
	println('--- base alone: exit ${code}')
	print(out)
}
