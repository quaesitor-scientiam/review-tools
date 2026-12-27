#!/usr/bin/env -S v

// rev 209 probe: two survivors that blind pass 4 called "equivalent by reading", run as mutants of
// the detector at commit a25934e against an input built to tell each from the original.
//
// trace: mutant `no_bang` removes the character `!` from the sentence-end test of
// sentence_ends. The input `// RFC 9846 section 6.1 closure alerts! RFC 9846 section 6.2 zebra
// quokka.` has two cites; with `!` as a sentence end they are two sentences and the cite of 6.1
// is ok; without it they are one sentence, the words `zebra` and `quokka` stand beside the cite of
// 6.1, and it is flagged: the two builds print different rows. Mutant `no_tail` removes
// `.all_before(' ')` from rfc_name_of; the input text starts `Request for Comments: 9846
// Independent` (spaces after the number), so the name becomes `RFC 9846   Independent`, not
// `RFC 9846`, and the cite of 6.2 is dropped instead of checked.
// controls: known-pass = the unmutated build on the first input prints `[1] ... §6.1 | ok` and
// exits 1 for the flagged 6.2 row; known-fail = each mutant prints a different row set from it.
//
// Usage: v run e_run.vsh [--commit a25934e]
import os
import flag

const bang_input = '// RFC 9846 section 6.1 closure alerts! RFC 9846 section 6.2 zebra quokka.\n'
const tail_input = '// RFC 9846 section 6.2 zebra quokka.\n'
const rfc_text = 'Request for Comments: 9846\n\n6.  Alert Protocol\n\n   Legal alerts.\n\n6.1.  Closure Alerts\n\n   The closure alerts are used to indicate orderly closure.\n\n6.2.  Error Alerts\n\n   Error handling in TLS is very simple.\n'

fn replace_once(src string, from string, to string) string {
	if src.count(from) != 1 {
		eprintln('anchor count ${src.count(from)}: ${from}')
		exit(2)
	}
	return src.replace(from, to)
}

fn build(src string, out string) {
	b := os.exec(['v', '-o', out, src])
	if b.exit_code != 0 {
		eprintln(b.output)
		exit(2)
	}
}

fn run(exe string, rfc string, file string) {
	r := os.exec([exe, '--rfc', rfc, file])
	println('    exit ${r.exit_code}')
	for l in r.output.split_into_lines() {
		if l.trim_space().starts_with('[') {
			println('    ${l.trim_space()}')
		}
	}
}

fn main() {
	mut fp := flag.new_flag_parser(os.args)
	commit := fp.string('commit', 0, 'a25934e', 'commit of the detector')
	work := os.join_path(os.temp_dir(), 'rev209_probe_${os.getpid()}')
	os.mkdir_all(work)!
	defer {
		os.rmdir_all(work) or {}
	}
	g := os.exec(['git', 'show', '${commit}:detectors/detect_cited_sections.v'])
	if g.exit_code != 0 {
		eprintln(g.output)
		exit(2)
	}
	orig := g.output
	no_bang := replace_once(orig, 'if text[i] in [`.`, `!`, `?`] &&', 'if text[i] in [`.`, `?`] &&')
	no_tail := replace_once(orig, "'Request for Comments:'.len..].trim_space().all_before(' ')", "'Request for Comments:'.len..].trim_space()")
	mut exes := map[string]string{}
	for name, src in {
		'orig':    orig
		'no_bang': no_bang
		'no_tail': no_tail
	} {
		s := os.join_path(work, '${name}.v')
		os.write_file(s, src)!
		exes[name] = os.join_path(work, name)
		build(s, exes[name])
	}
	rfc := os.join_path(work, 'rfc.txt')
	os.write_file(rfc, rfc_text)!
	os.write_file(os.join_path(work, 'a.v'), bang_input)!
	os.write_file(os.join_path(work, 'b.v'), tail_input)!
	tail_rfc := os.join_path(work, 'rfc_tail.txt')
	os.write_file(tail_rfc, rfc_text.replace('Request for Comments: 9846', 'Request for Comments: 9846   Independent'))!
	println('input a: ${bang_input.trim_space()}')
	for name in ['orig', 'no_bang'] {
		println('  ${name}:')
		run(exes[name], rfc, os.join_path(work, 'a.v'))
	}
	println('input b: ${tail_input.trim_space()} (name line: Request for Comments: 9846   Independent)')
	for name in ['orig', 'no_tail'] {
		println('  ${name}:')
		run(exes[name], tail_rfc, os.join_path(work, 'b.v'))
	}
	h := os.exec(['git', 'grep', '-c', '[a-z]! ', commit, '--', 'tests/detect_cited_sections/*/sample.v',
		'tests/detect_cited_sections/*/message'])
	println('fixtures at ${commit} with a sentence that ends in "!": ${h.output.split_into_lines().filter(it != '').len}')
}
