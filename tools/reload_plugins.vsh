#!/usr/bin/env -S v

// reload_plugins: load the add-on plugins of review-tools, so that sessions already running in
// Claude Code, Codex and OpenCode can use them at once, as Claude Code's /reload-plugins does for
// its own plugins.
//
// Usage: v run tools/reload_plugins.vsh [--plugins <folder>]
//
// An add-on plugin is a folder <plugins>/<name>/ (default <plugins>: ~/.review-tools/plugins,
// made when missing) holding:
//   plugin.json               {"name": "<name>", "version": "...", "description": "..."};
//                             name is the folder's name: lower-case letters, digits, single `-`
//   skills/<skill>/SKILL.md   optional; frontmatter between `---` lines, with a description
//   detectors.json            optional; {"detect_<x>": "<globs>"}, the form of the manifest in
//                             detectors/run_detectors.v: basename globs split by spaces, one `*` each
//   detectors/detect_<x>.v    one single-file V program per entry of detectors.json
//
// What a run does, under a lock (~/.review-tools/reload.lock) so that two runs never interleave:
//   1. Each skill is copied to rt-<plugin>-<skill>/ in ~/.claude/skills (Claude Code picks changes
//      there up in a running session; OpenCode reads that folder too) and in $CODEX_HOME/skills,
//      else ~/.codex/skills (Codex watches it). The copy's frontmatter `name:` becomes
//      rt-<plugin>-<skill>, at most 64 characters, and the copy holds the marker file
//      .review-tools-plugin. A folder of that name without the marker is never replaced.
//   2. ~/.review-tools/plugins.json (or the path in REVIEW_TOOLS_PLUGINS_FILE, when set) lists the
//      detectors; run_detectors.v reads the same file at each run.
//   3. A copy with the marker whose skill is gone is removed. A folder without the marker is
//      never touched.
// A plugin with any problem is refused as a whole: it is named on stderr, and what an earlier run
// installed for it (copies and detectors) stays as it was. The other plugins still load.
//
// Exit: 0 when every plugin loaded and every copy was made; 1 when a plugin was refused, a copy
// could not be made or removed, or the detector list could not be written (the old list then
// stays; on Windows a rename that is still denied after about 1 s of retries, see `rename`);
// 2 on a usage error, a --plugins folder that does not exist, a state or plugins folder that
// cannot be made or listed, or a lock not had within 60 s (nothing is changed then).
import os
import os.filelock
import x.json2
import time

const marker = '.review-tools-plugin'
// The names SKILL.md has in a copy while it is not in place: new, and old.
const staged_name = 'SKILL.md.staged'
const retired_name = 'SKILL.md.retired'
const max_name = 64

struct Manifest {
	name        string
	version     string
	description string
}

// Detector is one entry of plugins.json. run_detectors.v reads the same four fields.
struct Detector {
	plugin string
	stem   string
	path   string
	globs  string
}

struct Registry {
	detectors []Detector
}

struct Skill {
	plugin string
	name   string
	src    string
	target string
	text   string // SKILL.md as the copies hold it
}

struct Plugin {
	name      string
	skills    []Skill
	detectors []Detector
}

struct Run {
mut:
	problems int
}

fn (mut r Run) problem(msg string) {
	eprintln('reload_plugins: ${msg}')
	r.problems++
}

// valid_name reports whether `s` is a name the three harnesses accept as a skill name: 1 to 64
// lower-case letters, digits and single `-`, not at either end.
fn valid_name(s string) bool {
	if s.len == 0 || s.len > max_name || s.starts_with('-') || s.ends_with('-') || s.contains('--') {
		return false
	}
	return s.bytes().all((it >= `a` && it <= `z`) || (it >= `0` && it <= `9`) || it == `-`)
}

// valid_stem reports whether `s` is detect_ followed by lower-case letters, digits and `_`.
fn valid_stem(s string) bool {
	rest := s.all_after_first('detect_')
	return s.starts_with('detect_') && rest.len > 0
		&& rest.bytes().all((it >= `a` && it <= `z`) || (it >= `0` && it <= `9`) || it == `_`)
}

// files_of returns the paths, relative to `dir`, of every file below `dir`. A link anywhere below
// it, or anything that is neither a folder nor a regular file, is an error.
fn files_of(dir string) ![]string {
	mut out := []string{}
	for e in os.ls(dir)! {
		p := os.join_path(dir, e)
		if os.is_link(p) {
			return error('${p} is a link')
		}
		if os.is_dir(p) {
			for sub in files_of(p)! {
				out << e + '/' + sub
			}
		} else if os.is_file(p) {
			out << e
		} else {
			return error('${p} is not a regular file')
		}
	}
	return out
}

// skill_text checks the frontmatter of a SKILL.md and returns the text with its `name:` line set
// to `target` (inserted after the opening `---` when there is none). This is not a YAML reader: it
// asks only for the two things Codex refuses a skill without, a frontmatter block between `---`
// lines and a non-empty description line in it.
fn skill_text(text string, target string) !string {
	mut lines := text.split('\n')
	if lines.len == 0 || lines[0].trim_right('\r') != '---' {
		return error('SKILL.md has no frontmatter (a first line `---`)')
	}
	mut end := -1
	for i in 1 .. lines.len {
		if lines[i].trim_right('\r') == '---' {
			end = i
			break
		}
	}
	if end < 0 {
		return error('SKILL.md has no end to its frontmatter (a second line `---`)')
	}
	cr := if lines[0].ends_with('\r') { '\r' } else { '' }
	mut named := false
	mut described := false
	for i in 1 .. end {
		l := lines[i]
		if l.starts_with('description:') && l.all_after_first(':').trim_space() != '' {
			described = true
		}
		if l.starts_with('name:') {
			lines[i] = 'name: ${target}${cr}'
			named = true
		}
	}
	if !described {
		return error('SKILL.md has no description in its frontmatter')
	}
	if !named {
		lines.insert(1, 'name: ${target}${cr}')
	}
	return lines.join('\n')
}

// load_plugin reads the plugin in folder `dir`, named `name` by its folder, and returns it, or
// the first problem found. It changes nothing on disk.
fn load_plugin(dir string, name string) !Plugin {
	if !valid_name(name) {
		return error('the folder name is not lower-case letters, digits and single `-`')
	}
	mpath := os.join_path(dir, 'plugin.json')
	mtext := os.read_file(mpath) or { return error('cannot read plugin.json: ${err}') }
	m := json2.decode[Manifest](mtext) or { return error('plugin.json: ${err}') }
	if m.name != name {
		return error('plugin.json names "${m.name}", not its folder "${name}"')
	}
	mut skills := []Skill{}
	sdir := os.join_path(dir, 'skills')
	if os.is_link(sdir) {
		return error('skills is a link')
	}
	if os.is_dir(sdir) {
		mut snames := os.ls(sdir)!
		snames.sort()
		for s in snames {
			src := os.join_path(sdir, s)
			if !valid_name(s) {
				return error('skill folder "${s}" is not lower-case letters, digits and single `-`')
			}
			target := 'rt-${name}-${s}'
			if target.len > max_name {
				return error('skill "${s}": its copy name ${target} is longer than ${max_name} characters')
			}
			if os.is_link(src) || !os.is_dir(src) {
				return error('skills/${s} is not a folder')
			}
			for rel in files_of(src) or { return error('skill "${s}": ${err}') } {
				if rel == staged_name || rel == retired_name {
					return error('skill "${s}" holds a file named ${rel}, a name reload_plugins uses')
				}
			}
			text := os.read_file(os.join_path(src, 'SKILL.md')) or {
				return error('skill "${s}": cannot read SKILL.md: ${err}')
			}
			skills << Skill{
				plugin: name
				name:   s
				src:    src
				target: target
				text:   skill_text(text, target) or { return error('skill "${s}": ${err}') }
			}
		}
	}
	mut dets := []Detector{}
	dpath := os.join_path(dir, 'detectors.json')
	if os.exists(dpath) || os.is_link(dpath) {
		dtext := os.read_file(dpath) or { return error('cannot read detectors.json: ${err}') }
		dany := json2.decode[json2.Any](dtext) or { return error('detectors.json: ${err}') }
		if dany !is map[string]json2.Any {
			return error('detectors.json is not an object')
		}
		dmap := dany.as_map()
		mut stems := dmap.keys()
		stems.sort()
		for stem in stems {
			if !valid_stem(stem) {
				return error('detectors.json: "${stem}" is not detect_ and lower-case letters, digits, `_`')
			}
			value := dmap[stem] or { json2.Any(json2.null) }
			if value !is string {
				return error('detectors.json: the globs of ${stem} are not a string')
			}
			globs := value.str().split(' ').filter(it != '')
			if globs.len == 0 {
				return error('detectors.json: ${stem} names no glob')
			}
			for g in globs {
				if g.count('*') > 1 || g.contains('/') || g.contains('\\') {
					return error('detectors.json: ${stem}: glob "${g}" is not a base name with at most one `*`')
				}
			}
			src := os.join_path(dir, 'detectors', stem + '.v')
			if os.is_link(src) || !os.is_file(src) {
				return error('detectors.json names ${stem}, and detectors/${stem}.v is not a regular file')
			}
			dets << Detector{
				plugin: name
				stem:   stem
				path:   os.real_path(src).replace('\\', '/')
				globs:  globs.join(' ')
			}
		}
	}
	return Plugin{
		name:      name
		skills:    skills
		detectors: dets
	}
}

// check_ours returns an error unless `dir` is a folder this script made: not a link, holding the
// marker file, with no link below it.
fn check_ours(dir string) ! {
	if os.is_link(dir) {
		return error('${dir} is a link')
	}
	if !os.is_dir(dir) {
		return error('${dir} is not a folder')
	}
	if !os.is_file(os.join_path(dir, marker)) {
		return error('${dir} was not made by reload_plugins (it has no ${marker})')
	}
	files_of(dir)!
}

// remove_ours removes `dir` when check_ours allows it, and returns check_ours' error otherwise.
// The marker goes last, so that a removal stopped halfway leaves a folder still known as ours.
fn remove_ours(dir string) ! {
	check_ours(dir)!
	for e in os.ls(dir)! {
		if e == marker {
			continue
		}
		p := os.join_path(dir, e)
		if os.is_dir(p) {
			os.rmdir_all(p)!
		} else {
			os.rm(p)!
		}
	}
	os.rm(os.join_path(dir, marker))!
	os.rmdir(dir)!
}

// marker_plugin returns the plugin a marker file names, or '' when it names none.
fn marker_plugin(dir string) string {
	text := os.read_file(os.join_path(dir, marker)) or { return '' }
	for l in text.split_into_lines() {
		if l.starts_with('plugin=') {
			return l.all_after_first('=')
		}
	}
	return ''
}

fn C.MoveFileExW(&u16, &u16, u32) int
fn C.rename(&char, &char) int

// rename moves the file or folder `src` to the path `dst`, replacing a file at `dst`. It calls
// the system itself, because os.rename differs between V versions: vlang/v of 2026-11-22 (the
// commit CI builds) uses _wrename on Windows, which refuses to replace a file (EEXIST), and on
// every system moves `src` into `dst` when that is a folder; later versions replace.
// On Windows it is MoveFileExW with MOVEFILE_REPLACE_EXISTING, and a failed rename is tried
// again, up to 20 times 50 ms apart: a virus scanner or indexer opens a file it has just seen for
// a moment, and while it holds it, a rename of that file, over it, or of a folder around it is
// denied (on one C: drive, 15 of 60 renames over a file just written; one retry always did). Any
// failure is retried there, so a lasting one costs about 1 s before its error is returned.
// Elsewhere it is one call of rename(2).
fn rename(src string, dst string) ! {
	$if windows {
		w_src := src.replace('/', '\\')
		w_dst := dst.replace('/', '\\')
		mut code := 0
		for i in 0 .. 21 {
			if i > 0 {
				time.sleep(50 * time.millisecond)
			}
			// 1: MOVEFILE_REPLACE_EXISTING
			if C.MoveFileExW(w_src.to_wide(), w_dst.to_wide(), u32(1)) != 0 {
				return
			}
			code = int(C.GetLastError())
		}
		return error_with_code('failed to rename ${src} to ${dst}: ${os.error_win32(code: code).msg()}',
			code)
	} $else {
		if C.rename(&char(src.str), &char(dst.str)) != 0 {
			code := C.errno
			return error_with_code('failed to rename ${src} to ${dst}: ${os.posix_get_error_msg(code)}',
				code)
		}
	}
}

// install puts a copy of skill `s` at <root>/<s.target>. It is built beside it in a folder of its
// own and then renamed into place; a folder already at the target is replaced only when
// check_ours allows it. No folder but the target ever holds a SKILL.md: the new one is built as
// SKILL.md.staged and renamed once the folder is in place, and the old copy's SKILL.md is moved
// aside before that folder leaves its place. So a harness watching `root` never sees a second
// skill. On an error the target is as it was, except that its skill may be gone for the moment
// the error names. A staging folder an error leaves behind has the marker, and the next run
// removes it.
fn install(root string, s Skill) ! {
	os.mkdir_all(root)!
	final := os.join_path(root, s.target)
	tmp := os.join_path(root, '.${s.target}.tmp-${os.getpid()}')
	if os.exists(final) || os.is_link(final) {
		check_ours(final)!
	}
	if os.exists(tmp) || os.is_link(tmp) {
		remove_ours(tmp)!
	}
	os.mkdir(tmp)!
	// The marker first: a copy left half made by a run that was stopped is then known as ours.
	os.write_file(os.join_path(tmp, marker), 'plugin=${s.plugin}\nskill=${s.name}\n')!
	copy_into(s, tmp) or {
		remove_ours(tmp) or {}
		return err
	}
	live := os.join_path(final, 'SKILL.md')
	staged := os.join_path(final, staged_name)
	if !os.exists(final) {
		rename(tmp, final) or {
			remove_ours(tmp) or {}
			return err
		}
		rename(staged, live) or {
			remove_ours(final) or {}
			return error('the copy could not take its SKILL.md and was removed: ${err}')
		}
		return
	}
	retired := os.join_path(final, retired_name)
	had_live := os.exists(live)
	if had_live {
		rename(live, retired) or {
			remove_ours(tmp) or {}
			return err
		}
	}
	old := os.join_path(root, '.${s.target}.old-${os.getpid()}')
	rename(final, old) or {
		if had_live {
			rename(retired, live) or {}
		}
		remove_ours(tmp) or {}
		return err
	}
	rename(tmp, final) or {
		rename(old, final) or {}
		if had_live {
			rename(retired, live) or {}
		}
		remove_ours(tmp) or {}
		return err
	}
	rename(staged, live) or {
		return error('the new copy at ${final} has no SKILL.md yet (${staged_name}): ${err}')
	}
	remove_ours(old) or { return error('the old copy stays at ${old}: ${err}') }
}

// copy_into copies the files of skill `s` into the folder `dst`, SKILL.md as s.text under the
// name staged_name.
fn copy_into(s Skill, dst string) ! {
	for rel in files_of(s.src)! {
		to := os.join_path(dst, rel)
		os.mkdir_all(os.dir(to))!
		if rel == 'SKILL.md' {
			os.write_file(os.join_path(dst, staged_name), s.text)!
		} else {
			os.cp(os.join_path(s.src, rel), to)!
		}
	}
}

// remove_stale removes from `root` each folder with the marker that `keep` does not name, except
// those of a plugin in `held`, and leftovers of stopped runs. It returns how many skill copies it
// removed. A folder without the marker is never touched.
fn remove_stale(mut r Run, root string, keep map[string]bool, held map[string]bool) int {
	if !os.is_dir(root) {
		return 0
	}
	entries := os.ls(root) or {
		r.problem('cannot list ${root}: ${err}')
		return 0
	}
	mut removed := 0
	for e in entries {
		leftover := e.starts_with('.rt-') && (e.contains('.tmp-') || e.contains('.old-'))
		if !(e.starts_with('rt-') || leftover) || e in keep {
			continue
		}
		p := os.join_path(root, e)
		if os.is_link(p) || !os.is_file(os.join_path(p, marker)) {
			continue
		}
		if !leftover && marker_plugin(p) in held {
			continue
		}
		remove_ours(p) or {
			r.problem('cannot remove ${p}: ${err}')
			continue
		}
		if !leftover {
			removed++
		}
	}
	return removed
}

fn plural(n int, word string) string {
	return if n == 1 { '${n} ${word}' } else { '${n} ${word}s' }
}

fn usage() string {
	return 'usage: v run tools/reload_plugins.vsh [--plugins <folder>]'
}

fn main() {
	home := os.home_dir()
	state := os.join_path(home, '.review-tools')
	mut root := os.join_path(state, 'plugins')
	mut given := false
	mut i := 1
	for i < os.args.len {
		a := os.args[i]
		if a == '--plugins' && i + 1 < os.args.len {
			root = os.args[i + 1]
			given = true
			i++
		} else if a.starts_with('--plugins=') {
			root = a.all_after_first('=')
			given = true
		} else if a in ['-h', '--help'] {
			println(usage())
			exit(0)
		} else {
			eprintln(usage())
			exit(2)
		}
		i++
	}
	if given && !os.is_dir(root) {
		eprintln('reload_plugins: ${root} is not a folder; nothing was changed')
		exit(2)
	}
	os.mkdir_all(root) or {
		eprintln('reload_plugins: cannot make ${root}: ${err}')
		exit(2)
	}
	codex_home := os.getenv('CODEX_HOME')
	roots := [os.join_path(home, '.claude', 'skills'),
		os.join_path(if codex_home != '' { codex_home } else { os.join_path(home, '.codex') }, 'skills')]
	// run_detectors.v chooses the same file: REVIEW_TOOLS_PLUGINS_FILE, else this one.
	given_registry := os.getenv('REVIEW_TOOLS_PLUGINS_FILE')
	registry := if given_registry != '' {
		given_registry
	} else {
		os.join_path(state, 'plugins.json')
	}

	// The lock file lives in the state folder, which --plugins elsewhere does not make.
	os.mkdir_all(state) or {
		eprintln('reload_plugins: cannot make ${state}: ${err}; nothing was changed')
		exit(2)
	}
	lock_path := os.join_path(state, 'reload.lock')
	// The lock is on the whole of a file that is never removed. filelock.new removes its file on
	// release, and on Linux and macOS a run that had opened the old file could then lock it while a
	// newcomer locked a new one, so two runs went at once (23 of 160 runs failed in WSL). The file
	// is opened for appending, so a run never empties it under another run's lock.
	mut touch := os.open_file(lock_path, 'a') or {
		eprintln('reload_plugins: cannot open ${lock_path}: ${err}; nothing was changed')
		exit(2)
	}
	touch.close()
	mut guard := filelock.new_file(lock_path)
	// wait_acquire also gives false when the file cannot be opened, not only when it is held.
	if !guard.wait_acquire(60 * time.second) {
		eprintln('reload_plugins: could not lock ${lock_path} within 60 s (another reload holds it, or the file cannot be opened); nothing was changed')
		exit(2)
	}
	code := reload(root, roots, registry)
	guard.release()
	exit(code)
}

// reload does one run, with the lock held, and returns the exit code.
fn reload(root string, roots []string, registry string) int {
	mut r := Run{}
	mut names := os.ls(root) or {
		eprintln('reload_plugins: cannot list ${root}: ${err}; nothing was changed')
		return 2
	}
	names.sort()
	mut loaded := []Plugin{}
	mut held := map[string]bool{}
	mut targets := map[string]string{} // copy name -> plugin
	mut stems := map[string]string{} // detector stem -> plugin
	for name in names {
		pdir := os.join_path(root, name)
		if name.starts_with('.') || !os.is_dir(pdir) {
			continue
		}
		p := load_plugin(pdir, name) or {
			r.problem('${name}: ${err}; refused, what it had stays')
			held[name] = true
			continue
		}
		mut clash := ''
		for s in p.skills {
			if s.target in targets {
				clash = 'its copy ${s.target} has the name of one of plugin ${targets[s.target]}'
			}
		}
		for d in p.detectors {
			if d.stem in stems {
				clash = 'its detector ${d.stem} is also in plugin ${stems[d.stem]}'
			}
		}
		if clash != '' {
			r.problem('${name}: ${clash}; refused, what it had stays')
			held[name] = true
			continue
		}
		for s in p.skills {
			targets[s.target] = name
		}
		for d in p.detectors {
			stems[d.stem] = name
		}
		loaded << p
	}

	mut keep := map[string]bool{}
	mut nskills := 0
	mut ndets := 0
	for p in loaded {
		for s in p.skills {
			keep[s.target] = true
			nskills++
			for dst in roots {
				install(dst, s) or { r.problem('${p.name}: skill ${s.name}: ${err}') }
			}
		}
		ndets += p.detectors.len
	}
	mut removed := 0
	for dst in roots {
		removed += remove_stale(mut r, dst, keep, held)
	}

	// The detectors: those of the plugins loaded now, and what an earlier run listed for a plugin
	// refused now.
	mut dets := []Detector{}
	if held.len > 0 && os.is_file(registry) {
		old_text := os.read_file(registry) or { '' }
		old := json2.decode[Registry](old_text) or {
			r.problem('cannot read ${registry}: ${err}; the detectors of refused plugins are dropped')
			Registry{}
		}
		for d in old.detectors {
			if d.plugin in held && d.stem !in stems {
				dets << d
			}
		}
	}
	for p in loaded {
		dets << p.detectors
	}
	tmp := '${registry}.tmp-${os.getpid()}'
	os.write_file(tmp, json2.encode(Registry{ detectors: dets })) or {
		r.problem('cannot write ${tmp}: ${err}')
	}
	rename(tmp, registry) or {
		os.rm(tmp) or {}
		r.problem('cannot write ${registry}: ${err}')
	}

	mut line := 'Reloaded: ${plural(loaded.len, 'plugin')}, ${plural(nskills, 'skill')}, ${plural(ndets, 'detector')}'
	if removed > 0 {
		line += if removed == 1 {
			' (removed 1 stale skill copy)'
		} else {
			' (removed ${removed} stale skill copies)'
		}
	}
	if held.len > 0 {
		line += '; refused: ${held.keys().join(', ')}'
	}
	println(line)
	println('Skills in ${roots.join(' and ')}; detectors in ${registry}')
	return if r.problems > 0 { 1 } else { 0 }
}
