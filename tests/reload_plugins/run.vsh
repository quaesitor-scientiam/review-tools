#!/usr/bin/env -S v

// Cases for tools/reload_plugins.vsh and for the plugin detectors of detectors/run_detectors.v.
// Nothing under the user's home is touched: before any program is started, this process points
// its home folder (HOME, USERPROFILE), which every program it starts takes over, at a scratch
// folder, removes CODEX_HOME, and stops when the home folder did not change.
//
// Usage: v tests/reload_plugins/run.vsh      (from anywhere; exits 1 when a case fails)
//
// trace: case "controls / a good plugin": home = <work>/home, plugin folder
//        <home>/.review-tools/plugins/demo holds plugin.json {"name":"demo"}, skills/hello/SKILL.md
//        and detectors/detect_demo_flag.v; the reload copies the skill to
//        <home>/.claude/skills/rt-demo-hello/ and <home>/.codex/skills/rt-demo-hello/, with the
//        frontmatter name rewritten to rt-demo-hello and the marker file beside it, and
//        <home>/.review-tools/plugins.json lists detect_demo_flag with globs "*.v".
// controls: must pass: "a good plugin is loaded"; must fail: "a plugin whose name is not its
//           folder's is refused" (exit 1, no copy).
import os
import time

const repo = os.real_path(os.join_path(@DIR, '..', '..')).replace('\\', '/')
const script = repo + '/tools/reload_plugins.vsh'
const runner = repo + '/detectors/run_detectors.v'
const marker = '.review-tools-plugin'

struct T {
mut:
	reload string
	n      int
	fails  int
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

fn (t &T) run(args ...string) os.Result {
	mut cmd := [t.reload]
	cmd << args
	return os.exec(cmd)
}

fn put(path string, text string) {
	os.mkdir_all(os.dir(path)) or { panic(err) }
	os.write_file(path, text) or { panic(err) }
}

fn get(path string) string {
	return os.read_file(path) or { '<cannot read ${path}: ${err}>' }
}

fn skill_md(name string, body string) string {
	return '---\nname: ${name}\ndescription: says ${body}\n---\n\n${body}\n'
}

// plugin writes a plugin folder `name` under `root` with one skill per entry of `skills` and the
// detectors of `dets` (stem -> globs), each detector printing its stem and exiting 1.
fn plugin(root string, name string, skills []string, dets map[string]string) string {
	pdir := root + '/' + name
	os.rmdir_all(pdir) or {}
	put(pdir + '/plugin.json', '{"name": "${name}", "version": "1.0.0", "description": "test ${name}"}')
	for s in skills {
		put(pdir + '/skills/${s}/SKILL.md', skill_md(s, 'skill ${s} of ${name}'))
		put(pdir + '/skills/${s}/notes/extra.md', 'extra of ${s}\n')
	}
	if dets.len > 0 {
		mut lines := []string{}
		for stem, globs in dets {
			lines << '"${stem}": "${globs}"'
			put(pdir + '/detectors/${stem}.v', "import os\n\nfn main() {\n\tprintln('${stem} saw ' + os.args[1])\n\texit(1)\n}\n")
		}
		put(pdir + '/detectors.json', '{' + lines.join(', ') + '}')
	}
	return pdir
}

work := os.join_path(os.vtmp_dir(), 'reload_plugins_test_${os.getpid()}').replace('\\', '/')
os.rmdir_all(work) or {}
os.mkdir_all(work) or { panic(err) }
home := work + '/home'
os.mkdir_all(home) or { panic(err) }
os.setenv('VMODULES', os.vmodules_dir(), true)
os.setenv('HOME', home, true)
os.setenv('USERPROFILE', home.replace('/', os.path_separator), true)
os.unsetenv('CODEX_HOME')
os.unsetenv('XDG_CACHE_HOME')
if os.real_path(os.home_dir()) != os.real_path(home) {
	eprintln('the home folder of this process is still ${os.home_dir()}; no case is run')
	exit(2)
}
mut t := T{
	reload: work + '/reload.exe'
}
b := os.exec([@VEXE, '-skip-running', '-o', t.reload, script])
if b.exit_code != 0 {
	eprintln('cannot build ${script}: ${b.output}')
	exit(2)
}
plugins := home + '/.review-tools/plugins'
claude := home + '/.claude/skills'
codex := home + '/.codex/skills'
registry := home + '/.review-tools/plugins.json'

println('controls')
plugin(plugins, 'demo', ['hello'], {
	'detect_demo_flag': '*.v'
})
c1 := t.run()
c1md := get(claude + '/rt-demo-hello/SKILL.md')
t.check('a good plugin is loaded', c1.exit_code == 0 && c1md.contains('name: rt-demo-hello\n')
	&& !c1md.contains('name: hello') && get(codex + '/rt-demo-hello/SKILL.md') == c1md
	&& os.is_file(claude + '/rt-demo-hello/' + marker)
	&& get(claude + '/rt-demo-hello/notes/extra.md') == 'extra of hello\n'
	&& get(registry).contains('"stem":"detect_demo_flag"')
	&& c1.output.contains('Reloaded: 1 plugin, 1 skill, 1 detector'), 'exit ${c1.exit_code}: ${c1.output}\n${c1md}')
put(plugins + '/wrong/plugin.json', '{"name": "other"}')
put(plugins + '/wrong/skills/s/SKILL.md', skill_md('s', 'x'))
c2 := t.run()
t.check("a plugin whose name is not its folder's is refused", c2.exit_code == 1
	&& c2.output.contains('wrong:') && !os.exists(claude + '/rt-wrong-s')
	&& os.is_file(claude + '/rt-demo-hello/SKILL.md'), 'exit ${c2.exit_code}: ${c2.output}')
os.rmdir_all(plugins + '/wrong') or { panic(err) }
if t.fails > 0 {
	eprintln('a control failed: the script or this test is wrong; no other case is run')
	exit(1)
}

println('updates and removals')
put(plugins + '/demo/skills/hello/SKILL.md', skill_md('hello', 'changed body'))
u1 := t.run()
t.check('a changed skill is copied again', u1.exit_code == 0
	&& get(claude + '/rt-demo-hello/SKILL.md').contains('changed body')
	&& get(codex + '/rt-demo-hello/SKILL.md').contains('changed body'), 'exit ${u1.exit_code}: ${u1.output}')
plugin(plugins, 'demo', ['hello', 'bye'], {
	'detect_demo_flag': '*.v'
})
os.rmdir_all(plugins + '/demo/skills/hello') or { panic(err) }
u2 := t.run()
t.check('a removed skill loses its copies, a new one gets them', u2.exit_code == 0
	&& !os.exists(claude + '/rt-demo-hello') && !os.exists(codex + '/rt-demo-hello')
	&& os.is_file(claude + '/rt-demo-bye/SKILL.md') && u2.output.contains('removed 2'), 'exit ${u2.exit_code}: ${u2.output}')
put(claude + '/rt-mine/SKILL.md', skill_md('rt-mine', 'my own'))
put(claude + '/own-skill/SKILL.md', skill_md('own-skill', 'my own'))
u3 := t.run()
t.check('folders without the marker are left alone', u3.exit_code == 0
	&& os.is_file(claude + '/rt-mine/SKILL.md') && os.is_file(claude + '/own-skill/SKILL.md'), 'exit ${u3.exit_code}: ${u3.output}')
put(claude + '/rt-demo-hello/SKILL.md', skill_md('rt-demo-hello', 'my own, same name'))
plugin(plugins, 'demo', ['hello'], {
	'detect_demo_flag': '*.v'
})
u4 := t.run()
t.check('a folder of the same name without the marker is refused, not replaced', u4.exit_code == 1
	&& get(claude + '/rt-demo-hello/SKILL.md').contains('my own, same name')
	&& get(codex + '/rt-demo-hello/SKILL.md').contains('skill hello of demo')
	&& u4.output.contains('not made by reload_plugins'), 'exit ${u4.exit_code}: ${u4.output}')
os.rmdir_all(claude + '/rt-demo-hello') or { panic(err) }
os.rmdir_all(claude + '/rt-mine') or { panic(err) }

println('a plugin that turns bad keeps what it had')
u5 := t.run()
put(plugins + '/demo/detectors.json', '{"detect_demo_flag": "*.v", "detect_missing": "*.v"}')
u6 := t.run()
t.check('a broken plugin keeps its copies and its detectors', u5.exit_code == 0 && u6.exit_code == 1
	&& os.is_file(claude + '/rt-demo-hello/SKILL.md') && os.is_file(codex + '/rt-demo-hello/SKILL.md')
	&& get(registry).contains('detect_demo_flag') && u6.output.contains('detect_missing'), 'exit ${u5.exit_code}/${u6.exit_code}: ${u6.output}')

println('refusals')
mut refusals := map[string]string{}
refusals['two stars in a glob'] = '{"detect_demo_flag": "*_*.v"}'
refusals['a stem that is not detect_'] = '{"demo_flag": "*.v"}'
refusals['globs that are not a string'] = '{"detect_demo_flag": ["*.v"]}'
refusals['an empty glob list'] = '{"detect_demo_flag": " "}'
for what, text in refusals {
	plugin(plugins, 'demo', ['hello'], {
		'detect_demo_flag': '*.v'
	})
	put(plugins + '/demo/detectors.json', text)
	r := t.run()
	t.check('detectors.json with ${what} is refused', r.exit_code == 1 && r.output.contains('demo:'), 'exit ${r.exit_code}: ${r.output}')
}
plugin(plugins, 'demo', ['hello'], {
	'detect_demo_flag': '*.v'
})
put(plugins + '/demo/skills/hello/SKILL.md', '---\nname: hello\n---\n\nno description\n')
r1 := t.run()
t.check('a skill without a description is refused', r1.exit_code == 1 && r1.output.contains('description'), 'exit ${r1.exit_code}: ${r1.output}')
put(plugins + '/demo/skills/hello/SKILL.md', 'no frontmatter\n')
r2 := t.run()
t.check('a skill without frontmatter is refused', r2.exit_code == 1 && r2.output.contains('frontmatter'), 'exit ${r2.exit_code}: ${r2.output}')
long := 'a'.repeat(58)
plugin(plugins, 'demo', [long], map[string]string{})
r3 := t.run()
t.check('a skill whose copy name passes 64 characters is refused', r3.exit_code == 1
	&& r3.output.contains('64') && !os.exists(claude + '/rt-demo-${long}'), 'exit ${r3.exit_code}: ${r3.output}')
plugin(plugins, 'demo', ['Hello'], map[string]string{})
r4 := t.run()
t.check('a skill folder name with capitals is refused', r4.exit_code == 1, 'exit ${r4.exit_code}: ${r4.output}')
plugin(plugins, 'demo', ['x-y'], map[string]string{})
plugin(plugins, 'demo-x', ['y'], map[string]string{})
r5 := t.run()
t.check('two plugins whose copies would share a name: the second is refused', r5.exit_code == 1
	&& get(claude + '/rt-demo-x-y/SKILL.md').contains('of demo\n') && r5.output.contains('demo-x:'), 'exit ${r5.exit_code}: ${r5.output}')
os.rmdir_all(plugins + '/demo-x') or { panic(err) }
plugin(plugins, 'demo', ['hello'], {
	'detect_demo_flag': '*.v'
})
plugin(plugins, 'demo2', [], {
	'detect_demo_flag': '*.md'
})
r6 := t.run()
t.check('two plugins with the same detector: the second is refused', r6.exit_code == 1
	&& r6.output.contains('demo2:') && get(registry).count('"stem":"detect_demo_flag"') == 1, 'exit ${r6.exit_code}: ${r6.output}')
os.rmdir_all(plugins + '/demo2') or { panic(err) }
put(plugins + '/demo/skills/hello/SKILL.md.staged', 'x')
r8 := t.run()
t.check('a skill holding a file named SKILL.md.staged is refused', r8.exit_code == 1
	&& r8.output.contains('a name reload_plugins uses'), 'exit ${r8.exit_code}: ${r8.output}')
os.rm(plugins + '/demo/skills/hello/SKILL.md.staged') or { panic(err) }
put(claude + '/.rt-demo-hello.tmp-999/' + marker, 'plugin=demo\nskill=hello\n')
put(claude + '/.rt-demo-hello.tmp-999/SKILL.md.staged', 'left by a stopped run')
put(claude + '/.rt-demo-hello.old-998/SKILL.md', 'not ours')
r9 := t.run()
t.check('a staging folder left by a stopped run is removed, one without the marker stays', r9.exit_code == 0
	&& !os.exists(claude + '/.rt-demo-hello.tmp-999') && os.is_file(claude + '/.rt-demo-hello.old-998/SKILL.md')
	&& os.ls(claude + '/rt-demo-hello')!.sorted() == [marker, 'SKILL.md', 'notes'].sorted(), 'exit ${r9.exit_code}: ${r9.output}; ${os.ls(claude + '/rt-demo-hello') or { [] }}')
os.rmdir_all(claude + '/.rt-demo-hello.old-998') or { panic(err) }
mut linked := true
os.symlink(plugins + '/demo/plugin.json', plugins + '/demo/skills/hello/link.json') or {
	linked = false
}
if linked {
	r7 := t.run()
	t.check('a link inside a skill is refused', r7.exit_code == 1 && r7.output.contains('link'), 'exit ${r7.exit_code}: ${r7.output}')
	os.rm(plugins + '/demo/skills/hello/link.json') or { panic(err) }
} else {
	println('  left out: a link inside a skill (this account cannot make links)')
}
m := t.run('--plugins', work + '/no-such-folder')
t.check('a --plugins folder that does not exist changes nothing', m.exit_code == 2
	&& os.is_file(claude + '/rt-demo-hello/SKILL.md'), 'exit ${m.exit_code}: ${m.output}')

println('CODEX_HOME and two runs at once')
os.setenv('CODEX_HOME', work + '/codexhome', true)
ch := t.run()
os.unsetenv('CODEX_HOME')
t.check('CODEX_HOME names where the Codex copies go', ch.exit_code == 0
	&& os.is_file(work + '/codexhome/skills/rt-demo-hello/SKILL.md'), 'exit ${ch.exit_code}: ${ch.output}')
// A home with no ~/.review-tools yet, and --plugins naming a folder that exists: the state
// folder holding the lock is made, and the run does not wait for a lock it cannot take.
fresh := work + '/freshhome'
os.mkdir_all(fresh + '/own-plugins') or { panic(err) }
plugin(fresh + '/own-plugins', 'solo', ['one'], map[string]string{})
os.setenv('HOME', fresh, true)
os.setenv('USERPROFILE', fresh.replace('/', os.path_separator), true)
sw := time.now()
fh := t.run('--plugins', fresh + '/own-plugins')
secs := (time.now() - sw).seconds()
os.setenv('HOME', home, true)
os.setenv('USERPROFILE', home.replace('/', os.path_separator), true)
t.check('--plugins on a home with no .review-tools makes the state folder and loads', fh.exit_code == 0
	&& secs < 30 && os.is_file(fresh + '/.claude/skills/rt-solo-one/SKILL.md')
	&& os.is_file(fresh + '/.review-tools/plugins.json'), 'exit ${fh.exit_code} after ${secs:.0f} s: ${fh.output}')
// On Windows a scanner can hold a file it just saw open for a moment, and a rename over it or
// of the folder around it is then denied. Here a helper process holds the file open (fopen shares
// no deletion) for 300 ms of a run, and the run must wait that out, not fail.
$if windows {
	holder := work + '/holder.exe'
	put(work + '/holder.v', "import os\nimport time\n\nfn main() {\n\tmut f := os.open(os.args[1]) or { panic(err) }\n\tos.write_file(os.args[3], 'held') or { panic(err) }\n\ttime.sleep(os.args[2].int() * time.millisecond)\n\tf.close()\n}\n")
	hb := os.exec([@VEXE, '-o', holder, work + '/holder.v'])
	if hb.exit_code != 0 {
		eprintln('cannot build the holder: ${hb.output}')
		exit(2)
	}
	plugin(plugins, 'demo', ['hello'], {
		'detect_demo_flag': '*.md'
	})
	for what, held in {
		'the detector list':          registry
		'a file inside a skill copy': claude + '/rt-demo-hello/notes/extra.md'
	} {
		// The file is held by a process of its own: a handle of this process would be inherited by
		// the run, which would then hold the file itself for its whole life.
		ready := work + '/holder.ready'
		os.rm(ready) or {}
		mut h := os.new_process(holder)
		h.set_args([held, '300', ready])
		h.run()
		for _ in 0 .. 1000 {
			if os.exists(ready) {
				break
			}
			time.sleep(10 * time.millisecond)
		}
		if !os.exists(ready) {
			eprintln('the holder did not open ${held} within 10 s; no case is run')
			exit(2)
		}
		mut p := os.new_process(t.reload)
		p.set_redirect_stdio()
		p.run()
		h.wait()
		h.close()
		p.wait()
		out := p.stdout_slurp() + p.stderr_slurp()
		code := p.code
		p.close()
		t.check('a run waits out a moment in which ${what} is held open', code == 0
			&& get(registry).contains('"globs":"*.md"')
			&& os.ls(claude)!.filter(it.starts_with('.rt-')).len == 0, 'exit ${code}: ${out}')
		put(registry, '{"detectors":[]}')
	}
	plugin(plugins, 'demo', ['hello'], {
		'detect_demo_flag': '*.v'
	})
}
// The lock: a file that stays, and a run that waits while another process holds it (through
// os.filelock's new_file, the lock reload_plugins takes). A lock file removed on release let a
// waiter lock the removed file while a newcomer locked a new one.
lock_path := home + '/.review-tools/reload.lock'
t.check('the lock file stays after a run', os.is_file(lock_path), os.ls(home + '/.review-tools') or {
	[]string{}
}.str())
locker := work + '/locker.exe'
put(work + '/locker.v', "import os\nimport os.filelock\nimport time\n\nfn main() {\n\tmut f := os.open_file(os.args[1], 'a') or { panic(err) }\n\tf.close()\n\tmut l := filelock.new_file(os.args[1])\n\tl.acquire() or { panic(err) }\n\tos.write_file(os.args[3], 'locked') or { panic(err) }\n\ttime.sleep(os.args[2].int() * time.millisecond)\n\tl.release()\n}\n")
lb := os.exec([@VEXE, '-o', locker, work + '/locker.v'])
if lb.exit_code != 0 {
	eprintln('cannot build the locker: ${lb.output}')
	exit(2)
}
lready := work + '/locker.ready'
mut lk := os.new_process(locker)
lk.set_args([lock_path, '700', lready])
lk.run()
for _ in 0 .. 1000 {
	if os.exists(lready) {
		break
	}
	time.sleep(10 * time.millisecond)
}
if !os.exists(lready) {
	eprintln('the locker did not lock ${lock_path} within 10 s; no case is run')
	exit(2)
}
lsw := time.now()
lr := t.run()
lwait := (time.now() - lsw).milliseconds()
lk.wait()
lk.close()
t.check('a run waits while another process holds the lock', lr.exit_code == 0 && lwait >= 400,
	'exit ${lr.exit_code} after ${lwait} ms: ${lr.output}')
// Eight runs at once, five times. With a lock file that is removed on release (os.filelock's
// `new` on Linux), a waiter could lock the removed file while a newcomer locked a new one: 23 of
// 160 such runs failed in WSL, each on the other's staging folder.
mut codes := []int{}
mut bad_out := ''
for _ in 0 .. 5 {
	mut procs := []&os.Process{}
	for _ in 0 .. 8 {
		mut p := os.new_process(t.reload)
		p.set_redirect_stdio()
		p.run()
		procs << p
	}
	for mut p in procs {
		p.wait()
		if p.code != 0 && bad_out == '' {
			bad_out = p.stderr_slurp()
		}
		codes << p.code
		p.close()
	}
}
t.check('eight runs at once, five times, all end well, with one copy each', codes.all(it == 0)
	&& os.ls(claude)!.filter(it.starts_with('.rt-')).len == 0
	&& os.is_file(claude + '/rt-demo-hello/SKILL.md'), 'codes ${codes}, ${os.ls(claude)!}: ${bad_out}')

println('run_detectors runs plugin detectors')
target := work + '/target'
put(target + '/a.v', 'fn main() {}\n')
put(target + '/b.md', '# b\n')
for g in [['init', '-q'], ['add', '.'],
	['-c', 'user.name=t', '-c', 'user.email=t@t', 'commit', '-qm', 'x']] {
	mut cmd := ['git', '-C', target]
	cmd << g
	os.exec(cmd)
}
os.chdir(target) or { panic(err) }
d1 := os.exec([@VEXE, 'run', runner, '--only', 'detect_demo', 'a.v', 'b.md'])
t.check('a plugin detector runs on the files its globs name', d1.exit_code == 1
	&& d1.output.contains('[FLAG] demo/detect_demo_flag.v') && d1.output.contains('detect_demo_flag saw a.v')
	&& !d1.output.contains('saw b.md'), 'exit ${d1.exit_code}: ${d1.output}')
put(registry, '{"detectors": [{"plugin": "demo", "stem": "detect_info_leak", "path": "${plugins}/demo/detectors/detect_demo_flag.v", "globs": "*.v"}]}')
d2 := os.exec([@VEXE, 'run', runner, '--only', 'detect_info_leak', 'b.md'])
t.check('a plugin detector named like a built-in one is not run', d2.output.contains('detect_info_leak is built in')
	&& !d2.output.contains('demo/detect_info_leak'), 'exit ${d2.exit_code}: ${d2.output}')
put(registry, '{"detectors": [{"plugin": "demo", "stem": "detect_demo_gone", "path": "${work}/gone.v", "globs": "*.v"}]}')
d3 := os.exec([@VEXE, 'run', runner, '--only', 'detect_demo', 'a.v'])
t.check('a plugin detector whose file is gone gives no verdict', d3.exit_code == 2
	&& d3.output.contains('not built: demo/detect_demo_gone'), 'exit ${d3.exit_code}: ${d3.output}')
put(registry, '{not json')
d4 := os.exec([@VEXE, 'run', runner, '--only', 'detect_demo', 'a.v'])
t.check('an unreadable plugin list stops the run', d4.exit_code == 2 && d4.output.contains('plugins.json'), 'exit ${d4.exit_code}: ${d4.output}')
other_list := work + '/other/list.json'
os.mkdir_all(work + '/other') or { panic(err) }
os.setenv('REVIEW_TOOLS_PLUGINS_FILE', other_list, true)
e1 := t.run()
d5 := os.exec([@VEXE, 'run', runner, '--only', 'detect_demo', 'a.v'])
os.unsetenv('REVIEW_TOOLS_PLUGINS_FILE')
t.check('REVIEW_TOOLS_PLUGINS_FILE names the list for both programs', e1.exit_code == 0
	&& get(other_list).contains('"stem":"detect_demo_flag"') && d5.exit_code == 1
	&& d5.output.contains('[FLAG] demo/detect_demo_flag.v'), 'exit ${e1.exit_code}/${d5.exit_code}: ${e1.output}\n${d5.output}')
os.chdir(repo) or {}

println('${t.n} cases, ${t.fails} failed')
os.rmdir_all(work) or {}
exit(if t.fails > 0 { 1 } else { 0 })
