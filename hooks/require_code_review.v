// require_code_review is the commit gate: a PreToolUse hook that blocks `git commit` and
// `git push` unless /vreview has run on the current diff of the checkout the command commits to.
// The review records a fingerprint of the diff (`--mark`, below) in <git-dir>/.last_code_review;
// the gate computes the fingerprint again and denies the call when the two differ.
//
// It is the V form of hooks/require_code_review.sh, which it replaced (2026-11-28), check for
// check, with these differences:
//   - the closing-keyword check no longer needs perl, so it always runs;
//   - a `v` or `vnew` at the root of the checkout counts as its compiler only when it is a file;
//   - a marker that ends in CR LF passes on every system (the shell gate took it under Git Bash,
//     not on Linux);
//   - git writes the diff into the git folder to be read, so when that folder cannot be written
//     to, the commit is denied with that reason;
//   - with git's `color.ui=always` the shell pipeline hashed a coloured diff and this hashes the
//     plain one, so there a marker written by the pipeline does not match; one from `--mark` does.
// hooks/build_trace.vsh builds it to bin/require_code_review.exe (that name on every system) at
// session start, and hooks.json names that file and no shell, on the Bash and PowerShell tools.
// It reads the tool payload on stdin, prints a deny decision or nothing, and exits 0. From the
// moment it knows the command is a commit or a push, an early end of the program also denies:
// on Windows V ends it with exit 1 when a program cannot be started, and Claude Code then runs
// the command (see cut_short). Not covered: a crash that skips the C exit handlers, a killed
// gate, and the time limit in hooks.json. When the
// binary is missing, Claude Code warns that a hook gave no usable answer and runs the command, so
// commits are not gated (run 2026-11-28, with a hook that names a missing file). The build script
// says so when a build fails; with no `v` on PATH the build script cannot start either.
//
//   require_code_review.exe --mark [dir]
//
// records the fingerprint for the checkout that holds `dir` (default: the current folder), prints
// the checkout and the fingerprint, and exits 1, writing nothing, when `dir` is in no checkout or
// the diff cannot be read. It writes what `git diff HEAD | sha256sum | cut -d' ' -f1` writes,
// but for `color.ui=always` (above).
//
// The checks, in order:
//   1. Only a command that runs `git commit` or `git push` is gated (`git`, any `-x [arg]`
//      options, then the subcommand; `git --no-pager commit` is not matched, as before).
//   2. The checkout is the last folder the command names with cd, chdir, pushd, sl, Set-Location,
//      Push-Location or -C that lies in a git repository; with none, the session's folder (the
//      payload's `cwd`), and a relative name is read from there too. Only when the payload has no
//      `cwd` that is a folder, the folder the hook runs in, which Claude Code makes the project's
//      (in a worktree session another checkout). Not seen: a path in a variable, a
//      relative path after an earlier cd, a second checkout in one command.
//      A checkout in a repository with no work tree (a .git folder, a folder below one, a bare
//      repository) is denied: git push works there and there is no diff to check. One that is
//      in no repository is let through, since git fails there.
//      In checks 2 to 6, a git call of the check that fails denies the command: the gate cannot
//      tell. git's word that a folder is in no repository, that a branch has no commit yet, or
//      that it has no upstream (no_upstream_words) is an answer; with no upstream, check 3 reads
//      the command itself. Not covered: on Windows `git --exec-path`, which leads to
//      cygpath for a path such as `/tmp/x` (when it fails, the path is read as written; when it
//      cannot be started, the gate ends and denies), and a
//      call that succeeds and prints nothing where empty is a normal answer.
//   3. In the review-tools repository itself: no closing keyword (close, fix, resolve and their
//      -s, -d, -es, -ed forms) before an issue or PR reference, in the command and, for a push,
//      in each unpushed commit message. GitHub would close that PR.
//   4. In the review-tools repository itself: the reference page is in step with skills/ and
//      detectors/, and the reference check passes: bin/check_reference.exe beside this program,
//      built from hooks/check_reference.vsh. With no such program the commit is denied.
//   5. Nothing uncommitted: allowed.
//   6. Each added or changed .v, .vsh or .vv file passes `fmt -verify` of the checkout's own
//      compiler (`vnew`, `vnew.exe`, `v`, `v.exe` at its root), when it has one.
//   7. The fingerprint of `git diff HEAD` equals the recorded one.
// The plugin's files are found from the binary's own place, not from the checkout's .claude
// folder.
module main

import crypto.sha256
import os
import strings
import x.json2

const html_rel = 'reference/code-review-reference.html'
const dir_words = ['cd', 'chdir', 'pushd', 'sl', 'set-location', 'push-location']
// The characters that end a folder path written without quotes.
const path_stops = ' ;&|"\'()'
const closing_words = ['close', 'closes', 'closed', 'fix', 'fixes', 'fixed', 'resolve', 'resolves',
	'resolved']

fn main() {
	if os.args.len > 1 && os.args[1] == '--mark' {
		exit(mark(if os.args.len > 2 { os.args[2] } else { '.' }))
	}
	payload := os.get_raw_lines_joined()
	// Most calls are no commit and no push; leave before anything else.
	if !payload.contains('commit') && !payload.contains('push') {
		return
	}
	plugin_root := os.dir(os.dir(os.executable())).replace('\\', '/')
	reason := gate(payload, plugin_root)
	if reason != '' {
		println('{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":${json2.encode(reason)}}}')
	}
	// Past the exit handler that gate registers: the answer above is the whole answer.
	C.fflush(C.stdout)
	C._exit(0)
}

fn C._exit(code int)

// cut_short is the exit handler of a gate that was ended before it answered. It denies with a
// fixed text and allocates nothing, since a lack of memory is one cause of such an end.
fn cut_short() {
	C.fputs(c'{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"Blocked by require_code_review: the gate ended before it could decide whether this commit or push may go through. A program it needs may not have started. Retry. If it is denied again, check that git, and the v or vnew at the root of the checkout, start."}}\n',
		C.stdout)
	C.fflush(C.stdout)
	C._exit(0)
}

// Out is what a program left: its exit code (-1 when it is not on PATH), its stdout and
// its stderr.
struct Out {
	code int
	text string
	err  string
}

// run starts `cmd` with `args` and returns its exit code, stdout and stderr. The text is for
// names, ids and paths: on Windows it is not the program's bytes (a byte that is no UTF-8 comes
// back as U+FFFD), so a diff is never read this way (see diff_bytes). Each entry of `env` is set
// for this program alone, over the gate's own environment. Windows reads names without regard to
// case, so there every other spelling of such a name is removed first, or the program could read
// the old value.
fn run(cmd string, args []string, env map[string]string) Out {
	exe := if os.is_abs_path(cmd) {
		cmd
	} else {
		os.find_abs_path_of_executable(cmd) or { return Out{-1, '', '${cmd} is not on PATH'} }
	}
	mut p := os.new_process(exe)
	p.set_args(args)
	if env.len > 0 {
		mut all := os.environ()
		for k, v in env {
			$if windows {
				for old in all.keys() {
					if old.to_upper() == k.to_upper() {
						all.delete(old)
					}
				}
			}
			all[k] = v
		}
		p.set_environment(all)
	}
	code, text, errors := collect(mut p)
	return Out{code, text, errors}
}

// collect starts `p` and returns its exit code, its stdout and its stderr. It reads the two at
// once: a program that fills the pipe of one while the other is being read would wait for ever,
// and the hook with it.
fn collect(mut p os.Process) (int, string, string) {
	p.set_redirect_stdio()
	p.run()
	reader := spawn stderr_of(mut p)
	text := p.stdout_slurp()
	errors := reader.wait()
	p.wait()
	code := p.code
	p.close()
	return code, text, errors
}

// stderr_of reads the stderr of `p` to its end.
fn stderr_of(mut p os.Process) string {
	return p.stderr_slurp()
}

// git runs git in `dir` and returns what it left, without the line break at the end of stdout.
fn git(dir string, args []string) Out {
	return git_with(dir, args, map[string]string{})
}

// git_with is git with `env` set for that call.
fn git_with(dir string, args []string, env map[string]string) Out {
	mut all := ['-C', dir]
	all << args
	o := run('git', all, env)
	return Out{o.code, o.text.trim_right('\r\n'), o.err.trim_space()}
}

// no_answer is the error for a git call that told nothing. The gate denies on it: a call that
// failed is not one that found nothing.
fn no_answer(dir string, args []string, o Out) IError {
	return error('`git ${args.join(' ')}` in ${dir} ended with exit ${o.code}: ${o.err}')
}

// ask returns what git prints for a call that has to succeed.
fn ask(dir string, args []string) !string {
	o := git(dir, args)
	if o.code != 0 {
		return no_answer(dir, args, o)
	}
	return o.text
}

// ask_path is ask for a call whose true answer is never empty, a folder of the repository.
fn ask_path(dir string, args []string) !string {
	path := ask(dir, args)!
	if path == '' {
		return error('`git ${args.join(' ')}` in ${dir} succeeded and printed nothing')
	}
	return path
}

// inside_work_tree returns what `git rev-parse --is-inside-work-tree` prints in `dir`, or 'none'
// when git says that `dir` is in no repository. The call is made under LC_ALL=C, so that git says
// it in English.
fn inside_work_tree(dir string) !string {
	args := ['rev-parse', '--is-inside-work-tree']
	o := git_with(dir, args, {
		'LC_ALL': 'C'
	})
	if o.code == 0 {
		return o.text
	}
	if o.code == 128 && o.err.contains('not a git repository') {
		return 'none'
	}
	return no_answer(dir, args, o)
}

// no_upstream_words are git's ways to say that a branch has no upstream commit (git 2.52 and
// 2.54). The last is also what it says of an upstream ref that is broken or cannot be read.
const no_upstream_words = ['no upstream configured for branch', 'no such branch:',
	'HEAD does not point to a branch', 'not stored as a remote-tracking branch',
	'Needed a single revision']

// has_upstream reports whether the branch checked out in `dir` has an upstream commit. 'No' is
// read from git's words, asked for under LC_ALL=C: `rev-parse -q` says it by saying nothing,
// as it does for other failures, and adds no word to the lines that tracing writes.
fn has_upstream(dir string) !bool {
	args := ['rev-parse', '--verify', '@{upstream}']
	o := git_with(dir, args, {
		'LC_ALL': 'C'
	})
	if o.code == 0 {
		return true
	}
	if o.code == 128 && no_upstream_words.any(o.err.contains(it)) {
		return false
	}
	return no_answer(dir, args, o)
}

// has_commit reports whether HEAD of `dir` has a commit; false is a branch with none yet, which
// git's own words have to say, under LC_ALL=C.
fn has_commit(dir string) !bool {
	args := ['log', '-1', '--format=%T']
	o := git_with(dir, args, {
		'LC_ALL': 'C'
	})
	if o.code == 0 {
		return true
	}
	if o.code == 128 && o.err.contains('does not have any commits yet') {
		return false
	}
	return no_answer(dir, args, o)
}

// diff_bytes returns the bytes of `git diff HEAD` in the checkout at `repo_root`, as a shell
// redirect of it would hold them. git writes them to a file in `git_dir` itself, since a pipe
// read through V changes bytes on Windows. In a checkout with no commit yet there is no diff
// against HEAD and it returns no bytes, as the pipeline hashes none there. When the diff could
// not be written or read for another reason (a git folder that cannot be written to) it returns
// none: not knowing the diff is not taken for an empty one. A gate that is stopped before it
// returns (the hook's time limit) leaves that file, `.gate_diff.<pid>.tmp`, in the git folder.
fn diff_bytes(repo_root string, git_dir string) ?[]u8 {
	tmp := os.join_path(git_dir, '.gate_diff.${os.getpid()}.tmp')
	defer {
		os.rm(tmp) or {}
	}
	if git(repo_root, ['diff', 'HEAD', '--output=${tmp}']).code == 0 {
		return os.read_bytes(tmp) or { return none }
	}
	born := has_commit(repo_root) or { return none }
	if !born {
		return []u8{}
	}
	return none
}

// fingerprint returns the SHA-256 of `bytes` in hex, as `sha256sum` prints it.
fn fingerprint(bytes []u8) string {
	return sha256.sum(bytes).hex()
}

// mark records the fingerprint of the diff of the checkout that holds `dir` and returns the exit
// code: 0 when the marker was written, 1 when `dir` is in no checkout or the marker could not be
// written.
fn mark(dir string) int {
	top := git(dir, ['rev-parse', '--show-toplevel'])
	git_dir := git(dir, ['rev-parse', '--absolute-git-dir'])
	if top.code != 0 || git_dir.code != 0 || top.text == '' || git_dir.text == '' {
		eprintln('require_code_review --mark: ${dir} is in no git checkout; nothing written')
		return 1
	}
	bytes := diff_bytes(top.text, git_dir.text) or {
		eprintln('require_code_review --mark: cannot read the diff of ${top.text} (git could not write it into ${git_dir.text}); nothing written')
		return 1
	}
	fp := fingerprint(bytes)
	marker := os.join_path(git_dir.text, '.last_code_review')
	os.write_file(marker, fp + '\n') or {
		eprintln('require_code_review --mark: cannot write ${marker}: ${err}')
		return 1
	}
	note := if bytes.len == 0 { ' (nothing uncommitted)' } else { '' }
	println('marked ${top.text}: ${fp}${note}')
	return 0
}

// gate returns the reason the call in `payload` is denied, or '' when it is allowed.
// `plugin_root` is the folder that holds hooks/, skills/ and reference/. For a commit or a push
// it registers cut_short, which stays registered after it returns.
fn gate(payload string, plugin_root string) string {
	text := unescape(payload)
	if !runs_git(text, ['commit', 'push']) {
		return ''
	}
	at_exit(cut_short) or {
		return 'Blocked by require_code_review: cannot watch for an early end of the gate: ${err.msg()}'
	}
	return gate_checks(payload, text, plugin_root) or {
		'Blocked by require_code_review: cannot tell whether this commit or push may go through, since git did not answer: ${err.msg()}\nRetry. If it is denied again, run that git command by hand to see why.'
	}
}

// gate_checks is gate for a command that commits or pushes, `text` being the payload unescaped. It
// returns an error when a git call it needs tells nothing.
fn gate_checks(payload string, text string, plugin_root string) !string {
	target := target_dir(text, session_dir(payload))!
	inside := inside_work_tree(target)!
	if inside == 'none' {
		return ''
	}
	if inside != 'true' {
		return 'Blocked by require_code_review: ${target} is in a git repository but has no work tree (a .git folder, a folder below one, or a bare repository). git push works from there, but there is no diff to check, so the gate cannot pass it. Run the commit or push from the work tree.'
	}
	repo_root := ask_path(target, ['rev-parse', '--show-toplevel'])!
	git_dir := ask_path(target, ['rev-parse', '--absolute-git-dir'])!
	plugin_is_git := inside_work_tree(plugin_root)! != 'none'
	same_repo := is_same_repo(plugin_root, repo_root, plugin_is_git)!
	if same_repo {
		hits := closing_keyword_hits(text, repo_root)!
		if hits.len > 0 {
			return "Blocked by require_code_review: a closing keyword sits before an issue or PR reference, and GitHub would close that PR when this reaches review-tools main (this closed vlang/v#31407 twice). Reword so the keyword is not followed by the reference, even across a line break: end the subject without fix/fixes/close/resolve, or put 'From' or 'Source:' before the reference.\n" +
				hits.join('\n')
		}
	}
	page := page_problem(payload, plugin_root, repo_root, plugin_is_git, same_repo)!
	if page != '' {
		return page
	}
	bytes := diff_bytes(repo_root, git_dir) or {
		return 'Blocked by require_code_review: cannot read the diff of ${repo_root}: git could not write it into ${git_dir}, so the review marker cannot be checked. Make that folder writable, then retry.'
	}
	if bytes.len == 0 {
		return ''
	}
	unformatted := unformatted_files(repo_root)!
	if unformatted != '' {
		return unformatted
	}
	saved := (os.read_file(os.join_path(git_dir, '.last_code_review')) or { '' }).trim_right('\r\n')
	if fingerprint(bytes) == saved {
		return ''
	}
	return 'Blocked by require_code_review: the current uncommitted diff in ${repo_root} has not passed the project review (no review marker, or the diff changed since the last review). Run /vreview on this diff first — it records <git-dir>/.last_code_review — then retry. Phase R alone does NOT satisfy this; run the full review.'
}

// unescape returns `s` with the JSON string escapes undone that matter for reading a command:
// `\\` is `\`, `\"` is `"`, `\n` and `\r` are ` ; `, `\t` is a space. Any other escape stays.
fn unescape(s string) string {
	mut b := strings.new_builder(s.len)
	mut i := 0
	for i < s.len {
		if s[i] == `\\` && i + 1 < s.len {
			match s[i + 1] {
				`\\` {
					b.write_u8(`\\`)
					i += 2
					continue
				}
				`n`, `r` {
					b.write_string(' ; ')
					i += 2
					continue
				}
				`t` {
					b.write_u8(` `)
					i += 2
					continue
				}
				`"` {
					b.write_u8(`"`)
					i += 2
					continue
				}
				else {}
			}
		}
		b.write_u8(s[i])
		i++
	}
	return b.str()
}

// after_spaces returns the index after the spaces that start at `i`, or -1 when `s[i]` is no
// space.
fn after_spaces(s string, i int) int {
	mut j := i
	for j < s.len && s[j] == ` ` {
		j++
	}
	return if j > i { j } else { -1 }
}

// runs_git reports whether a line of `text` holds `git`, then any number of options (`-x` with
// an optional argument, bare or in quotes), then one of `subcommands` as a whole word.
fn runs_git(text string, subcommands []string) bool {
	for line in text.split('\n') {
		mut from := 0
		for {
			g := line.index_after('git', from) or { break }
			if git_tail(line, g + 3, subcommands) {
				return true
			}
			from = g + 1
		}
	}
	return false
}

// git_tail reports whether `s` from `i` on is spaces and a subcommand, after any options.
fn git_tail(s string, i int, subcommands []string) bool {
	j := after_spaces(s, i)
	if j < 0 || j >= s.len {
		return false
	}
	for w in subcommands {
		if s[j..].starts_with(w) {
			e := j + w.len
			if e == s.len || !s[e].is_letter() {
				return true
			}
		}
	}
	if s[j] != `-` {
		return false
	}
	mut k := j + 1
	for k < s.len && s[k].is_letter() {
		k++
	}
	if k == j + 1 {
		return false
	}
	// The option alone, then the option with each way to read its argument.
	if git_tail(s, k, subcommands) {
		return true
	}
	a := after_spaces(s, k)
	if a < 0 || a >= s.len {
		return false
	}
	if s[a] == `"` || s[a] == `'` {
		q := byte_after(s, s[a], a + 1)
		if q > a && git_tail(s, q + 1, subcommands) {
			return true
		}
	}
	mut e := a
	for e < s.len && s[e] != ` ` {
		e++
	}
	return git_tail(s, e, subcommands)
}

// byte_after returns the index of the first `c` in `s` at or after `from`, or -1.
fn byte_after(s string, c u8, from int) int {
	for i := from; i < s.len; i++ {
		if s[i] == c {
			return i
		}
	}
	return -1
}

// is_name_char reports whether `c` may stand before a folder command without ending the word
// before it: a letter, a digit, `_` or `-`.
fn is_name_char(c u8) bool {
	return c.is_letter() || c.is_digit() || c == `_` || c == `-`
}

// named_dirs returns the folders the command in `text` names, in order: the argument of each cd,
// chdir, pushd, sl, Set-Location and Push-Location (in any letter case, with an optional -Path
// or -LiteralPath) and of each `-C`, bare or in quotes.
fn named_dirs(text string) []string {
	mut out := []string{}
	for line in text.split('\n') {
		mut from := 0
		mut k := 0
		for k < line.len {
			if k == 0 || (k - 1 >= from && !is_name_char(line[k - 1])) {
				word_len := dir_word_len(line, k)
				if word_len > 0 {
					path, end := dir_argument(line, k + word_len)
					if end > 0 {
						out << path
						from = end
						k = end
						continue
					}
				}
			}
			k++
		}
	}
	return out
}

// dir_word_len returns the length of the folder command that starts at `s[k]`, or 0.
fn dir_word_len(s string, k int) int {
	rest := s[k..]
	if rest.starts_with('-C') {
		return 2
	}
	low := rest.to_lower()
	for w in dir_words {
		if low.starts_with(w) {
			return w.len
		}
	}
	return 0
}

// dir_argument reads spaces, an optional -Path or -LiteralPath, and a path from `s[i]`. It
// returns the path without its quotes and the index after it, or '' and -1.
fn dir_argument(s string, i int) (string, int) {
	j := after_spaces(s, i)
	if j < 0 || j >= s.len {
		return '', -1
	}
	if s[j] == `-` {
		low := s[j + 1..].to_lower()
		opt_len := if low.starts_with('literalpath') {
			11
		} else if low.starts_with('path') {
			4
		} else {
			0
		}
		if opt_len > 0 {
			a := after_spaces(s, j + 1 + opt_len)
			if a > 0 {
				path, end := path_at(s, a)
				if end > 0 {
					return path, end
				}
			}
		}
	}
	return path_at(s, j)
}

// path_at reads one path at `s[j]`: "in double quotes", 'in single quotes' (one character at
// least), or a run of characters other than space ; & | " ' ( ).
fn path_at(s string, j int) (string, int) {
	if j >= s.len {
		return '', -1
	}
	if s[j] == `"` || s[j] == `'` {
		q := byte_after(s, s[j], j + 1)
		if q > j + 1 {
			return s[j + 1..q], q + 1
		}
		return '', -1
	}
	mut e := j
	for e < s.len && !path_stops.contains_u8(s[e]) {
		e++
	}
	if e == j {
		return '', -1
	}
	return s[j..e], e
}

// session_dir returns the session's folder, the payload's `cwd`, when it names a folder that
// exists, else ''. Claude Code starts the hook in the project's folder, which in a worktree
// session is another checkout.
fn session_dir(payload string) string {
	decoded := json2.decode[json2.Any](payload) or { return '' }
	cwd := (decoded.as_map()['cwd'] or { return '' }).str()
	d := native_path(cwd)
	return if d != '' && os.is_dir(d) { d } else { '' }
}

// target_dir returns the folder the command commits in: the last named folder that exists and
// lies in a git work tree, a relative name read from `cwd`; with none, `cwd`. When `cwd` is ''
// both are read from the hook's own folder, '.'.
fn target_dir(text string, cwd string) !string {
	home := os.getenv_opt('HOME') or { os.home_dir() }
	mut target := if cwd != '' { cwd } else { '.' }
	for named in named_dirs(text) {
		mut d := named
		for prefix in ['~', '\$HOME', '\$env:USERPROFILE', '\$env:HOME'] {
			if d.starts_with(prefix) {
				d = home + d[prefix.len..]
				break
			}
		}
		d = native_path(d)
		if d != '' && cwd != '' && !os.is_abs_path(d) {
			d = os.join_path(cwd, d)
		}
		if d == '' || !os.is_dir(d) {
			continue
		}
		if inside_work_tree(d)! != 'none' {
			target = d
		}
	}
	return target
}

// native_path returns `p` as this system reads it. On Windows a path as Git Bash writes it
// (`/s/repo/x`) becomes `S:/repo/x`, and any other rooted one (`/tmp/x`) is asked of Git's own
// cygpath, when Git has one. Elsewhere `\` becomes `/`, and a path with a drive letter then
// names no folder.
fn native_path(p string) string {
	$if windows {
		if p.len >= 2 && p[0] == `/` && p[1].is_letter() && (p.len == 2 || p[2] == `/`) {
			return p[1..2].to_upper() + ':' + if p.len == 2 { '/' } else { p[2..] }
		}
		if p.starts_with('/') {
			cygpath := msys_tool('cygpath.exe')
			if cygpath != '' {
				o := run(cygpath, ['-w', p], map[string]string{})
				if o.code == 0 && o.text.trim_space() != '' {
					return o.text.trim_space()
				}
			}
		}
		return p
	} $else {
		if p.contains('\\') || (p.len >= 2 && p[0].is_letter() && p[1] == `:`) {
			return p.replace('\\', '/')
		}
		return p
	}
}

// msys_tool returns the full path of `name` in the usr/bin folder of the Git for Windows that
// `git` belongs to, or '' when there is none. `bash` on PATH may be the WSL one, which reads no
// Windows path.
fn msys_tool(name string) string {
	mut d := run('git', ['--exec-path'], map[string]string{}).text.trim_space().replace('\\', '/')
	for _ in 0 .. 5 {
		if d == '' || !d.contains('/') {
			break
		}
		candidate := d + '/usr/bin/' + name
		if os.is_file(candidate) {
			return candidate
		}
		d = d.all_before_last('/')
	}
	return ''
}

// is_same_repo reports whether the checkout at `repo_root` is the plugin's own repository: the
// same folder, or (the plugin being a git checkout) a work tree of the same repository.
fn is_same_repo(plugin_root string, repo_root string, plugin_is_git bool) !bool {
	if plugin_is_git {
		args := ['rev-parse', '--path-format=absolute', '--git-common-dir']
		a := ask_path(plugin_root, args)!
		b := ask_path(repo_root, args)!
		if a == b {
			return true
		}
	}
	return os.real_path(plugin_root) == os.real_path(repo_root)
}

// is_word_char reports whether `c` is a letter, a digit or `_`.
fn is_word_char(c u8) bool {
	return c.is_letter() || c.is_digit() || c == `_`
}

// is_ref_char reports whether `c` may stand in an owner or repository name.
fn is_ref_char(c u8) bool {
	return is_word_char(c) || c == `.` || c == `-`
}

// closing_matches returns each place in `text` where a closing keyword, as a whole word in any
// letter case, is followed (after spaces, line breaks, `:` or `;` only) by an issue or PR
// reference: `#12`, `owner/repo#12`, either after a `[` or `(`, or a github.com pull or issues
// URL. Each is returned with its white space runs made one space.
fn closing_matches(text string) []string {
	mut out := []string{}
	mut i := 0
	for i < text.len {
		if is_word_char(text[i]) && (i == 0 || !is_word_char(text[i - 1])) {
			mut e := i
			for e < text.len && is_word_char(text[e]) {
				e++
			}
			if text[i..e].to_lower() in closing_words {
				end := reference_end(text, e)
				if end > 0 {
					out << text[i..end].fields().join(' ')
					i = end
					continue
				}
			}
			i = e
			continue
		}
		i++
	}
	return out
}

// digits_end returns the index after the digits that start at `s[i]`, or -1 when there is none.
fn digits_end(s string, i int) int {
	mut j := i
	for j < s.len && s[j].is_digit() {
		j++
	}
	return if j > i { j } else { -1 }
}

// ref_run_end returns the index after the owner or repository name that starts at `s[i]`, or -1.
fn ref_run_end(s string, i int) int {
	mut j := i
	for j < s.len && is_ref_char(s[j]) {
		j++
	}
	return if j > i { j } else { -1 }
}

// reference_end returns the index after the issue or PR reference that follows `s[e]`, or -1.
fn reference_end(s string, e int) int {
	mut j := e
	for j < s.len && (s[j].is_space() || s[j] == `:` || s[j] == `;`) {
		j++
	}
	// `#12` or `owner/repo#12`, after an optional `[` or `(`.
	mut p := j
	if p < s.len && (s[p] == `[` || s[p] == `(`) {
		p++
	}
	a := ref_run_end(s, p)
	if a > 0 && a < s.len && s[a] == `/` {
		b := ref_run_end(s, a + 1)
		if b > 0 && b < s.len && s[b] == `#` {
			d := digits_end(s, b + 1)
			if d > 0 {
				return d
			}
		}
	}
	if p < s.len && s[p] == `#` {
		d := digits_end(s, p + 1)
		if d > 0 {
			return d
		}
	}
	// https://github.com/owner/repo/pull/12 or .../issues/12
	site := 'https://github.com/'
	if s.len - j >= site.len && s[j..j + site.len].to_lower() == site {
		owner := ref_run_end(s, j + site.len)
		if owner > 0 && owner < s.len && s[owner] == `/` {
			repo := ref_run_end(s, owner + 1)
			if repo > 0 && repo < s.len && s[repo] == `/` {
				low := s[repo + 1..].to_lower()
				kind_len := if low.starts_with('pull/') {
					5
				} else if low.starts_with('issues/') {
					7
				} else {
					0
				}
				if kind_len > 0 {
					return digits_end(s, repo + 1 + kind_len)
				}
			}
		}
	}
	return -1
}

// closing_keyword_hits returns one line per closing keyword before a reference: for a push with
// an upstream and a commit, in each unpushed commit message of `repo_root`; when those have none,
// in the command `text` itself.
fn closing_keyword_hits(text string, repo_root string) ![]string {
	mut hits := []string{}
	mut unpushed := ''
	if runs_git(text, ['push']) {
		// A branch with no commit has nothing unpushed, though it can have an upstream.
		if has_upstream(repo_root)! && has_commit(repo_root)! {
			unpushed = ask(repo_root, ['log', '--format=%h %B%x00', '@{upstream}..HEAD'])!
		}
	}
	for record in unpushed.split('\0') {
		fields := record.fields()
		if fields.len == 0 {
			continue
		}
		for m in closing_matches(record) {
			hits << 'commit ${fields[0]}: "${m}"'
		}
	}
	if hits.len == 0 {
		for m in closing_matches(text) {
			hits << 'in the command: "${m}"'
		}
	}
	return hits
}

// first_line returns the first line of `s`, or ''.
fn first_line(s string) string {
	return s.all_before('\n').trim_right('\r')
}

// page_problem returns the reason a commit in the plugin's own repository is denied because the
// reference page or the corpus is not in step with skills/ and detectors/, or ''. It checks only
// a checkout of the plugin's repository, or every checkout when the plugin is a plain copy with
// no git.
fn page_problem(payload string, plugin_root string, repo_root string, plugin_is_git bool, same_repo bool) !string {
	html := os.join_path(plugin_root, 'reference', 'code-review-reference.html')
	if !os.is_file(html) || (plugin_is_git && !same_repo) {
		return ''
	}
	mut stale := ''
	mut problems := ''
	if plugin_is_git {
		tracked := ask(repo_root, ['status', '--porcelain', '--untracked-files=no', '--', 'skills',
			'detectors'])!
		with_new := ask(repo_root, ['status', '--porcelain', '--untracked-files=all', '--', 'skills',
			':(glob)detectors/*.v'])!
		dirty_src := first_line(if tracked != '' { tracked } else { with_new })
		dirty_ref := ask(repo_root, ['status', '--porcelain', '--untracked-files=no', '--', html_rel])!
		if dirty_src != '' && dirty_ref == '' {
			stale = 'uncommitted change: ' + if dirty_src.len > 3 { dirty_src[3..] } else { '' }
		} else {
			// git log fails on a branch with no commit yet, which holds no page.
			mut last_html := ''
			if has_commit(repo_root)! {
				last_html = ask(repo_root, ['log', '-1', '--format=%H', '--', html_rel])!
			}
			if last_html != '' {
				// --no-merges: a merge only joins commits, and those commits are checked
				// one by one, on every branch the merge brought in. Counted by what it changes
				// against its first parent, the merge of a branch whose own commits are in step
				// read as a late change to skills/.
				late := ask(repo_root, ['rev-list', '-1', '--no-merges', '${last_html}..HEAD',
					'--', 'skills', 'detectors'])!
				if late != '' {
					short := ask(repo_root, ['log', '-1', '--format=%h', late])!
					stale = 'commit ${short} touched skills/ or detectors/ after the last change to ${html_rel}'
				}
			}
		}
		problems = reference_problems(plugin_root, repo_root, commit_rev(payload))
	} else {
		stale = newer_than_page(plugin_root, html)
	}
	if stale == '' && problems == '' {
		return ''
	}
	mut msg := 'Blocked by require_code_review: the reference page or corpus is not in step with this change. Follow CONTRIBUTING.md in the review-tools repo (page subtitle rev, changelog entry, angle cards and angleData panels, corpus rows in both copies), commit the page with the skill change, then retry. Check by hand with: v hooks/check_reference.vsh . <rev>'
	if stale != '' {
		msg += '\n- review docs changed (${stale}) but the page was not updated'
	}
	if problems != '' {
		msg += '\n' + problems
	}
	return msg
}

// reference_problems returns what the plugin's reference check prints about the checkout at
// `repo_root` for a change at rev `rev` ('' when the command names none), or '' when it passes.
// The check is the program hooks/build_trace.vsh builds into the plugin's bin/. When that
// program is missing or cannot be started, that is the problem returned: a check that did not
// run is not a check that passed.
fn reference_problems(plugin_root string, repo_root string, rev string) string {
	check := os.join_path(plugin_root, 'bin', 'check_reference.exe')
	if !os.is_file(check) {
		return '- the reference check is not built (no ${check.replace('\\', '/')}); build it with: v hooks/build_trace.vsh'
	}
	// os.exec, not os.Process: a program that cannot be started comes back as a failed result
	// here, where on Windows os.Process ends this gate, and the denial then could not name what
	// failed.
	o := os.exec([check, repo_root, rev])
	if o.exit_code == 0 {
		return ''
	}
	text := o.output.trim_right('\r\n')
	return if text == '' {
		'- the reference check ended with exit ${o.exit_code} and no message'
	} else {
		text
	}
}

// commit_rev returns the number in the first `vreview: rev N` of `payload`, or ''.
fn commit_rev(payload string) string {
	lead := 'vreview: rev '
	mut from := 0
	for {
		i := payload.index_after(lead, from) or { return '' }
		end := digits_end(payload, i + lead.len)
		if end > 0 {
			return payload[i + lead.len..end]
		}
		from = i + 1
	}
	return ''
}

// newer_than_page returns which review source of a plain copy of the plugin was changed after
// the page `html`, or ''. Times are whole seconds.
fn newer_than_page(plugin_root string, html string) string {
	page_time := os.file_last_mod_unix(html)
	mut sources := [os.join_path(plugin_root, 'skills', 'vreview', 'SKILL.md')]
	sources << os.glob(os.join_path(plugin_root, 'skills', 'code-review', '*.sh')) or { []string{} }
	sources << os.glob(os.join_path(plugin_root, 'detectors', '*.v')) or { []string{} }
	sources << os.join_path(plugin_root, 'skills', 'code-review', 'h2_conformance_matrix.md')
	sources << os.join_path(plugin_root, 'skills', 'code-review', 'quic_conformance_matrix.md')
	for src in sources {
		if os.is_file(src) && os.file_last_mod_unix(src) > page_time {
			return '${src.replace('\\', '/')} is newer than the HTML'
		}
	}
	misses := os.getenv_opt('CODE_REVIEW_MISSES_MD') or {
		os.join_path(plugin_root, 'reference', 'code-review-misses.md')
	}
	if os.is_file(misses) && os.file_last_mod_unix(misses) > page_time {
		return '${misses.replace('\\', '/')} is newer than the HTML'
	}
	return ''
}

// unformatted_files returns the reason a commit is denied because an added or changed .v, .vsh
// or .vv file of the checkout does not pass `fmt -verify` of the checkout's own compiler, or ''
// (also when the checkout has no compiler at its root).
fn unformatted_files(repo_root string) !string {
	mut v_bin := ''
	for name in ['vnew', 'vnew.exe', 'v', 'v.exe'] {
		candidate := os.join_path(repo_root, name)
		if os.is_file(candidate) && os.is_executable(candidate) {
			v_bin = candidate
			break
		}
	}
	if v_bin == '' {
		return ''
	}
	files := ask(repo_root, ['diff', 'HEAD', '--name-only', '--diff-filter=ACMR', '--', '*.v',
		'*.vsh', '*.vv'])!
	mut unformatted := ''
	for f in files.split_into_lines() {
		full := os.join_path(repo_root, f)
		if f == '' || !os.is_file(full) {
			continue
		}
		if run(v_bin, ['fmt', '-verify', full], map[string]string{}).code != 0 {
			unformatted += ' ' + f
		}
	}
	if unformatted == '' {
		return ''
	}
	return "Blocked by require_code_review: not vfmt'ed:${unformatted} — run '${os.file_name(v_bin).trim_string_right('.exe')} fmt -w <file>' on each as the LAST step before commit (even if you already formatted it earlier this session — a later edit can un-format it), then retry."
}
