#!/usr/bin/env -S v

// Cases for tools/install_answer_rules.vsh. Every target is a scratch file, and nothing under the
// user's home is touched: before anything can start the installer, this process points its own
// home folder, which every program it starts takes over, at a scratch folder, and it stops when
// that did not take. So an installer started with no target writes there. (V runs a .vsh that it
// is told to build with -o, unless -skip-running is given: a first form of this file started the
// installer that way with no target.)
//
// Usage: v tests/install_answer_rules/run.vsh      (from anywhere; exits 1 when a case fails)
//
// The installer is built once and that program is run for each case; one case starts it with
// `v run`, as the README says to. Run as root on Linux it also covers a link that another
// account made; as a user it prints which cases it left out.
import os

const repo = os.real_path(os.join_path(@DIR, '..', '..')).replace('\\', '/')
const script = repo + '/tools/install_answer_rules.vsh'
const mark = '### A weakness you list is work to do, not a disclosure'
const write_mark = '# Before writing code: design brief, then the V write-time sheet'
const is_windows = os.user_os() == 'windows'

struct T {
mut:
	work      string
	installer string
	n         int
	fails     int
}

fn (mut t T) check(name string, ok bool, detail string) {
	t.n++
	if ok {
		println('  ok: ${name}')
	} else {
		println('  FAIL: ${name}: ${detail}')
		t.fails++
	}
}

// install runs the built installer on `target` and returns its exit code and output.
fn (t &T) install(target string) os.Result {
	return os.exec([t.installer, target])
}

// put writes `text` to `path`, making its folder.
fn put(path string, text string) {
	os.mkdir_all(os.dir(path)) or { panic(err) }
	os.write_file(path, text) or { panic(err) }
}

fn get(path string) string {
	return os.read_file(path) or { '<cannot read ${path}: ${err}>' }
}

// count returns how many lines of `text` start with `start`.
fn count(text string, start string) int {
	return text.split('\n').filter(it.starts_with(start)).len
}

// build builds the installer at `source` into `out` without running it, or stops the run.
fn build(source string, out string) {
	res := os.exec([@VEXE, '-skip-running', '-o', out, source])
	if res.exit_code != 0 {
		eprintln('cannot build ${source}: ${res.output}')
		exit(2)
	}
}

// link makes `at` a link to `to` and reports whether it could.
fn link(to string, at string) bool {
	os.mkdir_all(os.dir(at)) or { panic(err) }
	os.symlink(to, at) or { return false }
	return os.is_link(at)
}

mut t := T{}
t.work = os.join_path(os.vtmp_dir(), 'install_rules_test_${os.getpid()}').replace('\\', '/')
os.rmdir_all(t.work) or {}
os.mkdir_all(t.work) or { panic(err) }
// The scratch home folder, set before the first program is started. V keeps its modules folder.
home := t.work + '/home'
os.mkdir_all(home) or { panic(err) }
os.setenv('VMODULES', os.vmodules_dir(), true)
os.setenv('HOME', home, true)
os.setenv('USERPROFILE', home.replace('/', os.path_separator), true)
if os.real_path(os.home_dir()) != os.real_path(home) {
	eprintln('the home folder of this process is still ${os.home_dir()}; no case is run')
	exit(2)
}
t.installer = t.work + '/installer.exe'
build(script, t.installer)
w := t.work
rules := get(repo + '/global/answer-rules.md')
format := get(repo + '/global/answer-format.md')
write_rules := get(repo + '/global/write-time-rules.md')
// sec: what every install leaves at the end of the target.
sec := '\n' + write_rules
bak := '.bak-answer-rules'
is_root := !is_windows && os.getuid() == 0

// A machine's file before the install: its own Answer Format section (worded its own way), then
// other sections.
head := '# Global Preferences\n\n## Answer Format (standing rule, applies everywhere)\n\n' +
	'1. Give the answer.\n2. **Skeptical review:** list the gaps.\n3. **Revised answer:** the delta.\n\n' +
	'Applies to all substantive answers; this machine has its own hook.\n\n'
tail := '## Environment\n\n- **Shell:** zsh\n\n## Notes\n\n- one\n'
before := head + tail
after := head + rules + '\n' + tail
after_all := after + sec

println('controls')
put(w + '/c1/CLAUDE.md', before)
c1 := t.install(w + '/c1/CLAUDE.md')
t.check('a file with the section gets the rules', c1.exit_code == 0 && get(w + '/c1/CLAUDE.md') == after_all,
	'exit ${c1.exit_code}: ${c1.output}')
os.mkdir_all(w + '/c2/CLAUDE.md') or { panic(err) }
c2 := t.install(w + '/c2/CLAUDE.md')
t.check('a folder at the target is refused', c2.exit_code == 1 && c2.output.contains('is not a regular file')
	&& os.ls(w + '/c2/CLAUDE.md')!.len == 0, 'exit ${c2.exit_code}: ${c2.output}')
if t.fails > 0 {
	println('a control failed; no other case means anything')
	exit(1)
}

println('A. no file yet')
a := t.install(w + '/a/CLAUDE.md')
t.check('exit 0 and says created', a.exit_code == 0 && a.output.starts_with('created: '),
	'exit ${a.exit_code}: ${a.output}')
t.check('a title, the format block, the rules, the write-time section, byte for byte',
	get(w + '/a/CLAUDE.md') == '# Global Preferences\n\n' + format + '\n' + rules + sec, get(w +
		'/a/CLAUDE.md'))
t.check('no backup made, and no second line', !os.exists(w + '/a/CLAUDE.md' + bak)
	&& !a.output.contains('added the write-time'), a.output)

println('B. an Answer Format section followed by other sections')
put(w + '/b/CLAUDE.md', before)
b := t.install(w + '/b/CLAUDE.md')
t.check('exit 0 and says added, and then that the section was added', b.exit_code == 0
	&& b.output.starts_with('added to the Answer Format section of ')
	&& b.output.contains('\nadded the write-time section to '), 'exit ${b.exit_code}: ${b.output}')
t.check('the rules sit at the end of that section, byte for byte', get(w + '/b/CLAUDE.md') == after_all,
	get(w + '/b/CLAUDE.md'))
t.check('the backup is the file as it was', get(w + '/b/CLAUDE.md' + bak) == before, get(w +
	'/b/CLAUDE.md' + bak))

println('C. run again on the result of B')
c := t.install(w + '/b/CLAUDE.md')
t.check('exit 0 and says already there, and nothing more', c.exit_code == 0
	&& c.output.starts_with('already there: ') && c.output.trim_space().split('\n').len == 1,
	'exit ${c.exit_code}: ${c.output}')
t.check('the file is unchanged', get(w + '/b/CLAUDE.md') == after_all, get(w + '/b/CLAUDE.md'))

println('D. the Answer Format section is the last one')
put(w + '/d/CLAUDE.md', head)
d := t.install(w + '/d/CLAUDE.md')
t.check('exit 0, the rules follow it, byte for byte', d.exit_code == 0
	&& get(w + '/d/CLAUDE.md') == head + '\n' + rules + sec, get(w + '/d/CLAUDE.md'))
put(w + '/d2/CLAUDE.md', '# T\n\n## Answer Format\n\n1. a')
d2 := t.install(w + '/d2/CLAUDE.md')
t.check('a last line with no line break gets one before the rules', d2.exit_code == 0
	&& get(w + '/d2/CLAUDE.md') == '# T\n\n## Answer Format\n\n1. a\n\n' + rules + sec, get(w +
	'/d2/CLAUDE.md'))

println('E. a file with neither the heading nor the format')
mine := '# Mine\n\n## Shell\n\n- use zsh\n'
put(w + '/e/CLAUDE.md', mine)
e := t.install(w + '/e/CLAUDE.md')
t.check('exit 0 and says appended the format and the rules', e.exit_code == 0
	&& e.output.starts_with('appended the format and the rules to '), 'exit ${e.exit_code}: ${e.output}')
t.check('own content, then the format block and the rules, byte for byte', get(w + '/e/CLAUDE.md') == mine +
	'\n' + format + '\n' + rules + sec, get(w + '/e/CLAUDE.md'))
put(w + '/e2/CLAUDE.md', '')
e2 := t.install(w + '/e2/CLAUDE.md')
t.check('an empty file gets the format and the rules', e2.exit_code == 0
	&& get(w + '/e2/CLAUDE.md') == '\n' + format + '\n' + rules + sec, get(w + '/e2/CLAUDE.md'))

println('F. a target path with a space, and the installer started with `v run`')
f := os.exec([@VEXE, 'run', script, w + '/f dir/CLAUDE.md'])
t.check('exit 0 and created', f.exit_code == 0 && f.output.starts_with('created: ')
	&& get(w + '/f dir/CLAUDE.md').contains(mark), 'exit ${f.exit_code}: ${f.output}')

println('G. a file of global/ is missing')
for missing in ['answer-rules.md', 'answer-format.md', 'write-time-rules.md'] {
	g := w + '/g_' + missing
	put(g + '/tools/install_answer_rules.vsh', get(script))
	for name in ['answer-rules.md', 'answer-format.md', 'write-time-rules.md'] {
		if name != missing {
			put(g + '/global/' + name, get(repo + '/global/' + name))
		}
	}
	build(g + '/tools/install_answer_rules.vsh', g + '/installer.exe')
	res := os.exec([g + '/installer.exe', g + '/CLAUDE.md'])
	t.check('[${missing}] exit 2, it names the file, and no target is written', res.exit_code == 2
		&& res.output.contains('missing ') && res.output.contains(missing)
		&& !os.exists(g + '/CLAUDE.md'), 'exit ${res.exit_code}: ${res.output}')
}

println('H. the heading written another way: other letter case, other level, more spaces')
for i, heading in ['## Answer format', '# ANSWER FORMAT (mine)', '### Answer Format',
	'##   Answer Format'] {
	top := '# T\n\n${heading}\n\n2. **Skeptical review:** x\n\n'
	put(w + '/h${i}/CLAUDE.md', top + '# Next top\n\n- z\n')
	h := t.install(w + '/h${i}/CLAUDE.md')
	t.check('[${heading}] added inside that section, no second format block', h.exit_code == 0
		&& h.output.starts_with('added to ')
		&& get(w + '/h${i}/CLAUDE.md') == top + rules + '\n# Next top\n\n- z\n' + sec, get(w +
		'/h${i}/CLAUDE.md'))
}
for i, not_heading in ['##Answer Format', 'Answer Format', '## The Answer Format', ' ## Answer Format'] {
	put(w + '/hn${i}/CLAUDE.md', '# T\n\n${not_heading}\n\n- z\n')
	hn := t.install(w + '/hn${i}/CLAUDE.md')
	t.check('[${not_heading}] is no Answer Format heading', hn.exit_code == 0
		&& hn.output.starts_with('appended the format and the rules to '), 'exit ${hn.exit_code}: ${hn.output}')
}

// Lines that stop where a heading would go on: hashes alone, and hashes with only spaces after.
put(w + '/hs/CLAUDE.md', '# T\n\n###\n\n##   \n\n#')
hs := t.install(w + '/hs/CLAUDE.md')
t.check('hashes alone and hashes with spaces are no headings, and do not stop the run', hs.exit_code == 0
	&& hs.output.starts_with('appended the format and the rules to '), 'exit ${hs.exit_code}: ${hs.output}')
put(w + '/hs2/CLAUDE.md', '# T\n\n## Answer Format\n\n1. a\n\n##\n\n- still inside\n\n## Next\n\n- z\n')
hs2 := t.install(w + '/hs2/CLAUDE.md')
t.check('hashes alone do not end the section', hs2.exit_code == 0
	&& get(w + '/hs2/CLAUDE.md') == '# T\n\n## Answer Format\n\n1. a\n\n##\n\n- still inside\n\n' + rules +
		'\n## Next\n\n- z\n' + sec, get(w + '/hs2/CLAUDE.md'))
put(w + '/hs3/CLAUDE.md', '# T\n\n## Answer Format\n\n1. a\n\n##   \n\n- after it\n')
hs3 := t.install(w + '/hs3/CLAUDE.md')
t.check('hashes with spaces after them are a heading with no words, and end the section',
	hs3.exit_code == 0
		&& get(w + '/hs3/CLAUDE.md') == '# T\n\n## Answer Format\n\n1. a\n\n' + rules + '\n##   \n\n- after it\n' + sec,
	get(w + '/hs3/CLAUDE.md'))

println('I. a section ends at a heading of its own level or above, not at a deeper one')
body := '1. a\n\n### Answer Format details\n\n- d\n\n#not-a-heading, no space after the hash\n\n### More of it\n\n- m\n\n'
put(w + '/i/CLAUDE.md', '# T\n\n## Answer Format\n\n' + body + '## Next\n\n- z\n')
i_res := t.install(w + '/i/CLAUDE.md')
t.check('the rules come after the deeper headings, before the next section', i_res.exit_code == 0
	&& get(w + '/i/CLAUDE.md') == '# T\n\n## Answer Format\n\n' + body + rules + '\n## Next\n\n- z\n' + sec,
	get(w + '/i/CLAUDE.md'))
put(w + '/i2/CLAUDE.md', '# T\n\n### Answer Format\n\n1. a\n\n## Above\n\n- z\n')
i2 := t.install(w + '/i2/CLAUDE.md')
t.check('a heading above the section ends it too', i2.exit_code == 0
	&& get(w + '/i2/CLAUDE.md') == '# T\n\n### Answer Format\n\n1. a\n\n' + rules + '\n## Above\n\n- z\n' + sec,
	get(w + '/i2/CLAUDE.md'))

println('J. two Answer Format headings')
put(w + '/j/CLAUDE.md', '# T\n\n## Answer Format\n\n1. a\n\n## Other\n\nx\n\n## Answer Format (again)\n\n2. b\n')
j := t.install(w + '/j/CLAUDE.md')
t.check('the rules go into the first one, once', j.exit_code == 0
	&& get(w + '/j/CLAUDE.md') == '# T\n\n## Answer Format\n\n1. a\n\n' + rules +
		'\n## Other\n\nx\n\n## Answer Format (again)\n\n2. b\n' + sec, get(w + '/j/CLAUDE.md'))

println('K. a # line inside a code fence is not a heading')
fenced := '# T\n\n## Answer Format\n\n```sh\n# Answer Format in a comment\n## not a heading\necho x\n```\n\n'
put(w + '/k/CLAUDE.md', fenced + '## Next\n\n- z\n')
k := t.install(w + '/k/CLAUDE.md')
t.check('the rules come after the fence, before the next section', k.exit_code == 0
	&& get(w + '/k/CLAUDE.md') == fenced + rules + '\n## Next\n\n- z\n' + sec, get(w + '/k/CLAUDE.md'))
put(w + '/k2/CLAUDE.md', '# T\n\n```md\n## Answer Format\n```\n\n## Shell\n\n- z\n')
k2 := t.install(w + '/k2/CLAUDE.md')
t.check('a heading that is only inside a fence does not count as the section', k2.exit_code == 0
	&& k2.output.starts_with('appended the format and the rules to '), 'exit ${k2.exit_code}: ${k2.output}')
put(w + '/k3/CLAUDE.md', '# T\n\n```md\nx\n```\n\n## Answer Format\n\n1. a\n\n## Next\n\n- z\n')
k3 := t.install(w + '/k3/CLAUDE.md')
t.check('a heading after a closed fence counts', k3.exit_code == 0
	&& get(w + '/k3/CLAUDE.md') == '# T\n\n```md\nx\n```\n\n## Answer Format\n\n1. a\n\n' + rules +
		'\n## Next\n\n- z\n' + sec, get(w + '/k3/CLAUDE.md'))

println('L. the format is there under another heading')
other := '# T\n\n## How I answer\n\n1. Give the answer.\n2. **Skeptical Review:** x\n3. **Revised answer:** y\n\n## Env\n\n- z\n'
put(w + '/l/CLAUDE.md', other)
l := t.install(w + '/l/CLAUDE.md')
t.check('exit 0 and says appended the rules', l.exit_code == 0
	&& l.output.starts_with('appended the rules to '), 'exit ${l.exit_code}: ${l.output}')
t.check('the rules alone are appended: no second format block', get(w + '/l/CLAUDE.md') == other + '\n' +
	rules + sec, get(w + '/l/CLAUDE.md'))

println('M. a file whose lines end in CRLF')
put(w + '/m/CLAUDE.md', '# T\r\n\r\n## Answer Format\r\n\r\n1. a\r\n\r\n## Env\r\n\r\n- z\r\n')
m := t.install(w + '/m/CLAUDE.md')
t.check('its own lines keep CRLF, the added ones end in LF, byte for byte', m.exit_code == 0
	&& get(w + '/m/CLAUDE.md') == '# T\r\n\r\n## Answer Format\r\n\r\n1. a\r\n\r\n' + rules +
		'\n## Env\r\n\r\n- z\r\n' + sec, get(w + '/m/CLAUDE.md'))

println('N. a target that is a link')
put(w + '/n/real.md', before)
if !link(w + '/n/real.md', w + '/n/CLAUDE.md') {
	println('  not run here: this account cannot make a link')
} else if is_windows {
	n := t.install(w + '/n/CLAUDE.md')
	t.check('on Windows a link is refused with exit 1, and it says why', n.exit_code == 1
		&& n.output.contains('is a link'), 'exit ${n.exit_code}: ${n.output}')
	t.check('the file behind it is unchanged and no backup is left', get(w + '/n/real.md') == before
		&& !os.exists(w + '/n/CLAUDE.md' + bak), get(w + '/n/real.md'))
	link(w + '/n/elsewhere.md', w + '/n3/CLAUDE.md')
	n3 := t.install(w + '/n3/CLAUDE.md')
	t.check('a dangling link is refused too, and nothing is made where it points', n3.exit_code == 1
		&& !os.exists(w + '/n/elsewhere.md'), 'exit ${n3.exit_code}: ${n3.output}')
} else {
	n := t.install(w + '/n/CLAUDE.md')
	t.check('the link stays a link and the file behind it gets the rules', n.exit_code == 0
		&& os.is_link(w + '/n/CLAUDE.md') && get(w + '/n/real.md') == after_all, 'exit ${n.exit_code}: ${n.output}')
	link(w + '/q/elsewhere.md', w + '/q/CLAUDE.md')
	q := t.install(w + '/q/CLAUDE.md')
	t.check('a dangling link of this account: the file is made where it points, and the link stays',
		q.exit_code == 0 && q.output.starts_with('created: ') && os.is_link(w + '/q/CLAUDE.md')
			&& os.is_file(w + '/q/elsewhere.md'), 'exit ${q.exit_code}: ${q.output}')
	put(w + '/x/real.md', after)
	link(w + '/x/real.md', w + '/x/CLAUDE.md')
	x := t.install(w + '/x/CLAUDE.md')
	t.check('a link to a file with the rules and without the section: the file gets the section',
		x.exit_code == 0 && os.is_link(w + '/x/CLAUDE.md') && get(w + '/x/real.md') == after_all,
		'exit ${x.exit_code}: ${x.output}')
	os.mkdir_all(w + '/n4/folder') or { panic(err) }
	link(w + '/n4/folder', w + '/n4/CLAUDE.md')
	n4 := t.install(w + '/n4/CLAUDE.md')
	t.check('a link to a folder is refused, and nothing is put in the folder', n4.exit_code == 1
		&& n4.output.contains('is not a regular file') && os.ls(w + '/n4/folder')!.len == 0,
		'exit ${n4.exit_code}: ${n4.output}')
}

println('O. a file this account cannot write or read')
if is_root {
	println('  not run here: root can write and read every file')
} else {
	for name, text in {
		'o': before
		'v': after
	} {
		put(w + '/${name}/CLAUDE.md', text)
		os.chmod(w + '/${name}/CLAUDE.md', 0o444) or { panic(err) }
		o := t.install(w + '/${name}/CLAUDE.md')
		t.check('[${name}] refused with exit 1, and it says why', o.exit_code == 1
			&& o.output.contains('cannot be written'), 'exit ${o.exit_code}: ${o.output}')
		t.check('[${name}] the file is unchanged and no backup is left', get(w + '/${name}/CLAUDE.md') == text
			&& !os.exists(w + '/${name}/CLAUDE.md' + bak), get(w + '/${name}/CLAUDE.md'))
		os.chmod(w + '/${name}/CLAUDE.md', 0o644) or { panic(err) }
	}
	if is_windows {
		println('  not run here: a folder that cannot be written to, a file that cannot be read (no such modes)')
	} else {
		os.mkdir_all(w + '/o2') or { panic(err) }
		os.chmod(w + '/o2', 0o555) or { panic(err) }
		o2 := t.install(w + '/o2/CLAUDE.md')
		t.check('a new file in a folder it cannot write fails, and never says created', o2.exit_code == 1
			&& !o2.output.contains('created') && !os.exists(w + '/o2/CLAUDE.md'), 'exit ${o2.exit_code}: ${o2.output}')
		os.chmod(w + '/o2', 0o755) or { panic(err) }
		put(w + '/o3/CLAUDE.md', before)
		os.chmod(w + '/o3/CLAUDE.md', 0o200) or { panic(err) }
		o3 := t.install(w + '/o3/CLAUDE.md')
		os.chmod(w + '/o3/CLAUDE.md', 0o644) or { panic(err) }
		t.check('a file it cannot read is refused, unchanged, with no backup', o3.exit_code == 1
			&& o3.output.contains('cannot be read') && get(w + '/o3/CLAUDE.md') == before
			&& !os.exists(w + '/o3/CLAUDE.md' + bak), 'exit ${o3.exit_code}: ${o3.output}')
	}
}

println('P. a link at the target that another account made')
if !is_root {
	println('  not run here: making a link for another account needs root (run this file as root on Linux)')
} else {
	put(w + '/p/real.md', before)
	link(w + '/p/real.md', w + '/p/CLAUDE.md')
	os.exec(['chown', '-h', '65534', w + '/p/CLAUDE.md'])
	p := t.install(w + '/p/CLAUDE.md')
	t.check('refused with exit 1, and it says why', p.exit_code == 1
		&& p.output.contains('a link that another account made'), 'exit ${p.exit_code}: ${p.output}')
	t.check('the file behind the link is unchanged and no backup is left', get(w + '/p/real.md') == before
		&& !os.exists(w + '/p/CLAUDE.md' + bak), get(w + '/p/real.md'))
	// The owner is asked about for a link only: a plain file that this account can write is
	// changed whoever owns it.
	put(w + '/p2/CLAUDE.md', before)
	os.exec(['chown', '65534', w + '/p2/CLAUDE.md'])
	p2 := t.install(w + '/p2/CLAUDE.md')
	t.check('a plain file of another account that can be written gets the rules', p2.exit_code == 0
		&& get(w + '/p2/CLAUDE.md') == after_all, 'exit ${p2.exit_code}: ${p2.output}')
	link(w + '/p3/elsewhere.md', w + '/p3/CLAUDE.md')
	os.exec(['chown', '-h', '65534', w + '/p3/CLAUDE.md'])
	p3 := t.install(w + '/p3/CLAUDE.md')
	t.check('a dangling link of another account is refused, and nothing is made where it points',
		p3.exit_code == 1 && p3.output.contains('a link that another account made')
			&& !os.exists(w + '/p3/elsewhere.md'), 'exit ${p3.exit_code}: ${p3.output}')
	put(w + '/p4/real.md', after_all)
	link(w + '/p4/real.md', w + '/p4/CLAUDE.md')
	os.exec(['chown', '-h', '65534', w + '/p4/CLAUDE.md'])
	p4 := t.install(w + '/p4/CLAUDE.md')
	t.check('such a link to a file that has the rules is refused too, not reported as there',
		p4.exit_code == 1 && !p4.output.contains('already there'), 'exit ${p4.exit_code}: ${p4.output}')
}

println('S. the answer rules are there, the write-time section is not')
put(w + '/s/CLAUDE.md', after)
s := t.install(w + '/s/CLAUDE.md')
t.check('exit 0, says already there, then says the section was added', s.exit_code == 0
	&& s.output.starts_with('already there: ') && s.output.contains('\nadded the write-time section to '),
	'exit ${s.exit_code}: ${s.output}')
t.check('the section is appended, byte for byte', get(w + '/s/CLAUDE.md') == after_all, get(w +
	'/s/CLAUDE.md'))
t.check('the backup is the file as it was, without the section', get(w + '/s/CLAUDE.md' + bak) == after,
	get(w + '/s/CLAUDE.md' + bak))
s2 := t.install(w + '/s/CLAUDE.md')
t.check('a second run changes nothing and does not say added', s2.exit_code == 0
	&& get(w + '/s/CLAUDE.md') == after_all && !s2.output.contains('added the write-time'), s2.output)

println('T. the write-time section is there, the answer rules are not')
put(w + '/t/CLAUDE.md', before + sec)
tr := t.install(w + '/t/CLAUDE.md')
t.check('the rules are added, the section stays single, and no line says it was added', tr.exit_code == 0
	&& tr.output.starts_with('added to the Answer Format section of ')
	&& count(get(w + '/t/CLAUDE.md'), write_mark) == 1 && count(get(w + '/t/CLAUDE.md'), mark) == 1
	&& !tr.output.contains('added the write-time'), 'exit ${tr.exit_code}: ${tr.output}')
t.check('the backup is the file as it was, with its section', get(w + '/t/CLAUDE.md' + bak) == before + sec,
	get(w + '/t/CLAUDE.md' + bak))
put(w + '/t2/CLAUDE.md', mine + sec)
t2 := t.install(w + '/t2/CLAUDE.md')
t.check('the same for a file that gets the format and the rules appended', t2.exit_code == 0
	&& get(w + '/t2/CLAUDE.md') == mine + sec + '\n' + format + '\n' + rules
	&& !t2.output.contains('added the write-time'), get(w + '/t2/CLAUDE.md'))
put(w + '/t3/CLAUDE.md', other + sec)
t3 := t.install(w + '/t3/CLAUDE.md')
t.check('and for a file that gets the rules alone', t3.exit_code == 0
	&& get(w + '/t3/CLAUDE.md') == other + sec + '\n' + rules && !t3.output.contains('added the write-time'),
	get(w + '/t3/CLAUDE.md'))

println('U. an earlier backup is replaced')
put(w + '/u/CLAUDE.md', before)
put(w + '/u/CLAUDE.md' + bak, 'an older backup\n')
u := t.install(w + '/u/CLAUDE.md')
t.check('the backup holds the file as it was before this run', u.exit_code == 0
	&& get(w + '/u/CLAUDE.md' + bak) == before, get(w + '/u/CLAUDE.md' + bak))

println('Y. no target named: the file in the home folder')
t.check('nothing was put in the scratch home folder before this case', os.ls(home)!.len == 0,
	os.ls(home)!.str())
y := os.exec([t.installer])
t.check('it creates .claude/CLAUDE.md in the home folder', y.exit_code == 0
	&& y.output.starts_with('created: ') && get(home + '/.claude/CLAUDE.md').contains(mark),
	'exit ${y.exit_code}: ${y.output}')
y2 := os.exec([t.installer, ''])
t.check('an empty target means the same file', y2.exit_code == 0
	&& y2.output.starts_with('already there: '), 'exit ${y2.exit_code}: ${y2.output}')

os.rmdir_all(t.work) or {}
println('${t.n} cases, failures: ${t.fails}')
if t.fails > 0 {
	exit(1)
}
