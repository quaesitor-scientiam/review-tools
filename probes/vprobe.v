// vprobe: executed probes for /vreview. A rule that asks the reviewer to imagine a case (another
// account, a second copy of the program, a mutated line) is applied unevenly from one review to
// the next. These probes run the case and print what happened, so the row is measured.
//
// Usage (`-w` hides the compiler's warnings):
//   v -w run probes/vprobe.v matrix <spec.json> [--all]
//   v -w run probes/vprobe.v race   <spec.json>
//   v -w run probes/vprobe.v mutate <spec.json> [--list]
//   v -w run probes/vprobe.v trace  <spec.json>
//   v -w run probes/vprobe.v siblings <spec.json>
//   v -w run probes/vprobe.v asm    <spec.json>
//   v -w run probes/vprobe.v faults <spec.json>      (Linux only)
// The Windows time limit has its own tests, run on Windows: v test probes/vprobe_windows_test.v
//
// matrix: runs `cmd` once per (place, kind of object, account) with the base build and with the
//   head build, each time over a fresh copy of the same tree, and prints the cells where the two
//   differ: the object kept by one and removed by the other, another exit code, other paths kept or
//   removed because the object was there, or a change outside the tree's own folders.
//   Kinds: own_file, own_dir, own_empty_dir, link_to_file, link_to_dir; started as root on Linux
//   or WSL (`wsl -u root`) also other_file, other_dir, other_link_to_file, other_link_to_dir
//   (uid 65534; the link is that account's, what it points to is not), root_file, root_dir.
//   Accounts: user; started as root also root, with the same environment (HOME kept), which is
//   what `sudo` does where HOME is preserved.
//   `places` are folders an object is put inside; `named` are paths an object is created at (a
//   name pattern the code looks for, exact and near-miss).
// race: runs `copies` copies of `cmd` at once over a fresh tree, `rounds` times per build, with an
//   optional `actor` command looping beside them. Prints the rounds where a copy failed, the
//   rounds whose final tree differs from the tree one copy alone leaves, the actor's own failures
//   and what the copies printed. `base` may be left out. A line that one copy alone never
//   prints, in a round that ends with the tree one copy alone leaves, is listed and flagged: it
//   says something was kept, skipped or failed that the final tree does not show.
//   A window timing cannot hit is held open: `edits` put `{pause}` at a line of a scratch copy of
//   the source, `build` builds the program from it (the source is restored right after), and
//   `in_pause` is run once per round while the program waits at that line. `{pause}` is V code.
// mutate: applies each one-line mutant, runs `test`, restores the file, and prints KILLED or
//   SURVIVED. A killed mutant names the tests that newly fail, so "killed only by a test of
//   something else" is visible. Its own controls: the unmutated tests run twice first and again
//   after every fourth mutant (`control_every` changes that), a null mutant (a comment appended)
//   runs once per file, and every killed mutant runs a second time. A test that fails without a
//   mutant or under the null mutant is named and shows no kill; one that fails in only one of a
//   mutant's two runs is named and shows no kill of that mutant only, which reads UNSTABLE when
//   no other test killed it.
//   FLAKY names the tests that differ between unmutated runs.
//   Each finished mutant prints a progress line on stderr (`[n/N] key file:line outcome (secs,
//   folder k)`, with `tree` the copy `copy_<k>` it ran in; the verdict comes at the end) and
//   adds a row to the journal `<spec>.journal`, written at once.
//   With `tree`, the mutants run in `jobs` copies of the tree at once, and a rerun over the same
//   tree and commands takes from the journal the mutants it already ran, so a run that was
//   stopped goes on where it stopped (the unmutated runs are made again).
// trace: wraps every call of the named bool functions of `source`, and of the bool functions
//   that call them, runs `test` once, restores the files, and prints for each shape of input which
//   caller brought it to the function and in which tests. An input one caller is tested with and
//   another never sees is a missing test for that caller. With `test_file`, each test function
//   announces itself, so the tests are named. Only tests that run the code in their own process
//   are seen. The first argument of each wrapped call is evaluated twice (once to print it).
// siblings: compares the sites of one situation in `source`. A site is a line that holds one of
//   `markers` (the raw condition, such as `os.is_link(`); without markers, a call of any local
//   function that several functions call, one of them newly since `changed_from` (the same file
//   at the last reviewed revision). For every local function called near one site (`window`
//   lines either side, default 12) that its function did not call at the base, it prints the
//   sibling sites that do not reach it. A check added at one site and not at its twins shows as
//   a row. `functions` limits the sites to those functions. A marker written `a<or>b` takes a
//   line with either text as a site: one situation that different functions reach through
//   different calls (`is_dir(<or>kind_of_existing_path(` for "a look at a path").
// asm: for code that predicts what an assembler does with a template. Each of `sequences` is
//   statements separated by `;`, with `{a|b}` for a directive argument or a word to vary. Every
//   choice and every split of the statements into lines (a gap is a new line or a space) becomes
//   a row; each row runs through `check` (the checker, on `wrap` with the template put in) and
//   through every one of `assemblers`. Flagged: the assemblers disagree (one refuses, or they
//   encode it differently), or two rows that differ only in a choice assemble differently while
//   the checker's verdict is the same (or the same while the verdict differs).
// faults: for code that reads a state from a failed call ("the lock is held"). Runs `cmd` over a
//   fresh tree once with no fault (the control) and once per code of each fault, with the base
//   build and with the head build. In each run one call fails with that code on one object,
//   through an `LD_PRELOAD` shim vprobe builds with `cc`; every matching call fails, not only the
//   first. Calls: `fcntl` (fcntl, fcntl64 with F_SETLK, F_SETLKW, F_OFD_SETLK, F_OFD_SETLKW, any
//   lock type), `open` (open, open64, openat, openat64 and their `__*_2` forms, any access mode),
//   `fstat` (fstat, fstat64). Each row prints the calls that failed (hits), the exit code and the
//   paths kept, removed or created against the control; the output of each distinct report is
//   printed under it, with `{root}` for the tree and `{err}` for the code's own message. Flagged:
//   codes of different `meanings` that give the same report on one build (the program cannot
//   tell them apart), and a code whose base and head rows differ in exit code or paths. Output that
//   changes from run to run (a pid, a time, an error number printed as a number) gives each code a
//   report of its own and hides a shared one: keep it out of `cmd`'s output. A head row
//   whose fault was never hit is an error (exit 2): the object or the call is wrong, or the
//   program makes the call where the shim cannot see it (a static build, a call inside the C
//   library such as fopen's open). A base row never hit is shown as such and still compared.
//   Linux only; elsewhere it exits 2.
//
// Spec (JSON; paths in `places` and `named` are relative to the tree's root):
//   base, head   the two executables (matrix, race)
//   cmd          the command; {bin}, {root} and {work} are replaced
//   env          environment for every command; {root} is replaced. Set every variable the
//                command reads to a path under {root}, or to "" to clear it.
//   prepare      run once with the head build in the empty root, then kept as the template every
//                cell starts from (for a tree only real commands can build)
//   setup        run in every fresh root before the object is placed; must be deterministic
//   work         scratch folder. It must be new, empty or one vprobe made: vprobe deletes `root`
//                and `template` inside it, and keeps the folder. A relative name is the folder
//                of that name where vprobe was started. Without it vprobe makes a new
//                folder in the temp folder (`TMPDIR` when set, on macOS too, where V's own
//                temp folder is always /tmp; a `TMPDIR` that names no folder stops vprobe with
//                exit 2), with a random part in its name so that nothing
//                planted there is used (on Linux and macOS mode 700, or 755 when started as root
//                so that `user` can reach it; on Windows the temp folder's permissions). It is
//                removed when vprobe exits, a failed run included; a vprobe that is killed
//                leaves it
//   user         matrix as root: the account that owns the tree
//   places, named, shapes, kinds, accounts  matrix. Write a place or name as `label: path`, the
//                label being its kind of place (private, shared, ...): rows are grouped by it.
//                shapes: [{at, label, shape, values}] makes the names from a pattern the code
//                parses, `{name}-{id}.ext` with values {name, id}: the exact name and its
//                malformed forms (a field empty, dropped, not digits, with a leading zero).
//   copies (2), rounds (20), actor          race
//   edits [{file, line, find, replace}], build, in_pause   race with a held-open window: `replace`
//                is `find` with `{pause}` in front; `head` names the program `build` produces
//   test, build, mutants [{file, line, find, replace, note}], fail_regex, control_may_fail,
//                tree, tree_skip, jobs, confirm, control_every, work   mutate
//   source, functions   mutate: also generate the mutants of these functions of `source`, one per
//                clause of each `&&`/`||` condition and of each bracketed group in it, one per
//                early-return guard (it never fires), one per `if` guard of any body (it always
//                fires), two per lone comparison that is stored or returned (always true, always
//                false), and one per call of a local `fn name(x string) string` (the argument as it
//                came), three per `for x in items {` loop (it sees only the first item, only the
//                last, the items in reverse order), one more for a loop with a `continue` of its
//                own (it stops after the first item that gets past the skips), and one per
//                statement that only releases a resource (a close, a free, an unlock; alone or
//                in a one-line `defer { ... }`; a method call may end in `or {}` or `!`),
//                with that statement dropped, and one per
//                statement that only stores a value in a field (`a.b = x`), with that statement
//                dropped, and one per call that only respells a string (`.to_lower()`,
//                `.trim_space()`, `.trim_left(cut)`), with that call left out.
//                A comparison with an integer literal or a `.len` gives one per neighbouring
//                operator (`!=` as `<` and `>`, `<` as `<=`), and `x.len - N` in brackets two, N
//                one less and one more; a `for` header, and a `.len` or a mask against
//                0, give none (rev 185).
//                A statement that only adds to a list (`a << x`) gives one with that statement
//                dropped (a value that may do something, such as a call or an `or` block, still
//                runs, as `_ = f()`), and `x in list` one as
//                a look at the first entry (`x in list#[..1]`); on a map that does not compile,
//                and the mutant is listed as not applicable, as is a dropped append that does not
//                compile (rev 205).
//                Not every such statement or look gives one: `append_statement` and
//                `neighbour_edits` say which forms are left alone.
//                `--list` prints them unrun.
//   changed_from mutate: the same file at the revision the last mutation run covered (the merge
//                base for the first run). Every function whose text differs is added to
//                `functions`, so a function changed after its last run cannot be left out.
//                Every top-level integer constant whose line differs also gets two mutants,
//                its value halved and doubled (rev 148). Required whenever `source` is given.
//   changed_lines_only  mutate: keep only the generated mutants on lines that differ from
//                `changed_from` (a function's lines outside a longest common subsequence with the
//                base's function of the same header line; every line of a function whose header
//                is new). It prints how many it left out. Off by default: the rule of /vreview is
//                the whole changed function.
//   tree         mutate: the folder that holds every mutant file. The mutants then run in copies
//                of it (`.git` and the top-level names in `tree_skip` left out), each copy checked
//                against the tree by a hash of its files before use, and the tree is never
//                mutated. Every command runs in the tree or in a copy, so a command that names the
//                tree's path is refused (with either slash, on Windows in any case; another
//                spelling, such as a link to it, is not seen). The unmutated tests run once in
//                the tree and then once in every copy at once: a test that fails in a copy and not in the tree (it needs
//                `.git`, or the copies share a path or a port) stops the run with exit 2. The
//                copies are made in `work` (new, empty, or made by vprobe; not inside the tree
//                unless `tree_skip` leaves it out) or in a new temp folder. A journal row counts
//                for a mutant with the same key, file and line.
//                Files a build or the tests write into the tree change its hash: name them in
//                `tree_skip`, or a rerun starts over.
//   jobs         mutate: the number of copies with `tree` (default 4); without `tree`, 1.
//   confirm      mutate: a command that runs only the named tests, `{tests}` replaced by their
//                names joined by commas (V: `v -run-only {tests} test file_test.v`). A killed
//                mutant is confirmed by it when every name fails again; otherwise (a helper's name,
//                which the filter does not select, or a test that fails only after another) the
//                whole `test` runs a second time, as without it.
//   control_every mutate: how many mutants a copy (or the one folder) applies between two runs of
//                the unmutated tests. Left out or 0: 4. -1: none between mutants (the runs before
//                the mutants and the null mutants stay). Any other negative number is refused.
//                A rerun may change it: the journal does not depend on it. Each control costs a
//                rebuild and a full run of `test`, so a larger number or -1 finishes sooner and
//                notices a test that went flaky or a build that stuck later.
//   source, functions, test, test_file      trace
//   source, changed_from, markers, functions, window   siblings
//   dispositions mutate: a file of `id<TAB>key<TAB>kind<TAB>reason` rows, one per survivor (kind
//                finding, stated, limit or equivalent; an equivalent row quotes in backticks the
//                code that makes the mutant change nothing, or holds `probe: <command> =>
//                "<text>"`, a command that must exit 0 and print the text, run in `tree` (else
//                vprobe's current folder), for a fact outside the file; rev 170). The key, printed beside each
//                survivor, names the mutant; a row whose key is not its id's mutant is refused.
//                Without the file, survivors print as a template and the run exits 1.
//   assemblers [{name, cmd}], sequences, wrap, check, work   asm
//   base, head, cmd, env, setup, prepare, work, user, faults [{call, object, codes, meanings}]
//                faults: `object` is a path under the tree (`{uid}` replaced by the user's id),
//                matched exactly after its folder is resolved; `meanings` maps a label to codes,
//                such as {"held": [11, 13], "failure": [4, 5, 22, 37, 95]}: every code of
//                `codes` under exactly one label, and no other code
//
// Time limit: every spec command (cmd, prepare, setup, actor, in_pause, build, test, check, the
// assemblers) still running after 600 s is ended, with the processes it started, and counts as
// exit 124 (mutate: "KILLED (exit 124: the tests hung or crashed)", unless an unmutated run of the
// tests reached the limit too: then the mutant is "TIMEOUT, not a kill", untested, and the run
// exits 1; rev 119). On Linux and macOS each runs
// under `timeout -k 10 600`: at the limit SIGTERM goes to the command's process group, and 10 s
// later SIGKILL (exit 137). GNU coreutils sends that SIGKILL to the whole group; uutils coreutils
// (Ubuntu 26.04's `/usr/bin/timeout`) sends it to the command's own process only, so there a
// process the command started that ignores SIGTERM survives. On macOS the SIGTERM step was
// measured to end the group (SKILL.md rule 4, 2026-11-15); its SIGKILL step was not checked.
// On Windows each runs in a Job Object of its own, which ends every process in it, or is ended
// with `taskkill /T /F` when no job can be made. A process that survives (it ignores SIGTERM under
// uutils, or left the group with `setsid`) keeps the run waiting while it holds the command's
// output open.
//
// Exit: 0 nothing flagged; 1 something flagged (rows to read, not automatically defects) or
// something could not be run (a skipped cell, an untested mutant, a pause never reached);
// 2 usage or environment errors, and a faults head row whose fault was never hit.
module main

import os
import crypto.rand
import json2
import regex
import time
import hash.fnv1a
import strconv
import v.pref
import v.scanner
import v.token

const user_kinds = ['own_file', 'own_dir', 'own_empty_dir', 'link_to_file', 'link_to_dir']
const root_kinds = ['other_file', 'other_dir', 'other_link_to_file', 'other_link_to_dir', 'root_file',
	'root_dir']
const outside = 'zz_outside'
const other_uid = 65534
// limit_secs bounds every command vprobe runs from a spec: `timeout` on Linux and macOS, a Job
// Object on Windows (`run_limited`). A command ended by it reports exit 124 (137 if `timeout`
// had to send SIGKILL).
const limit_secs = 600

struct Mutant {
	file    string
	line    int
	find    string
	replace string
	note    string
mut:
	// key names the mutant in a disposition row; `assign_mutant_keys` sets it.
	key string
}

// assign_mutant_keys gives each mutant a key made of its file's name, its note (function and
// kind), the text it finds and its replacement, and a count for twins with all four the same.
// The line and the place in the list are left out, so a row keeps naming its mutant when a new
// mutant kind renumbers the list (rev 125) or an edit above moves the line.
fn assign_mutant_keys(mut ms []Mutant) {
	mut seen := map[string]int{}
	for mut m in ms {
		base := '${os.base(m.file)}\x00${m.note}\x00${m.find}\x00${m.replace}'
		n := seen[base]
		seen[base] = n + 1
		m.key = 'k${fnv1a.sum32_string('${base}\x00${n}'):08x}'
	}
}

// Shape is a name pattern the code under test parses, such as `{name}-{id}.ext` in folder `at`.
struct Shape {
	at     string
	label  string
	shape  string
	values map[string]string
}

struct Spec {
mut:
	base               string
	head               string
	cmd                string
	prepare            string
	setup              string
	env                map[string]string
	work               string
	user               string
	places             []string
	named              []string
	shapes             []Shape
	kinds              []string
	accounts           []string
	copies             int
	rounds             int
	actor              string
	build              string
	test               string
	fail_regex         string
	control_may_fail   bool
	mutants            []Mutant
	source             string
	functions          []string
	ignore_tests       []string
	test_file          string
	edits              []Mutant
	in_pause           string
	changed_from       string
	markers            []string
	window             int
	dispositions       string
	tree               string
	tree_skip          []string
	jobs               int
	confirm            string
	control_every      int
	changed_lines_only bool
	assemblers         []Assembler
	sequences          []string
	wrap               string
	check              string
	faults             []Fault
}

// Fault is one system call made to fail on one object, once per code of `codes` (faults).
// `meanings` puts each code under the label of what it means (`held`, `failure`, ...).
struct Fault {
	call     string
	object   string
	codes    []int
	meanings map[string][]int
}

// Assembler is one tool the build may hand a template to: `cmd` runs in a folder holding `x.s`,
// exits non-zero when it refuses the file, and prints the disassembly (`objdump -d` lines).
struct Assembler {
	name string
	cmd  string
}

struct Ctx {
	spec      Spec
	work      string
	root      string
	template  string
	root_mode bool
	uid       int
	gid       int
}

struct Cell {
	target  string
	label   string // the kind of place: private, shared, ...
	named   bool
	kind    string
	account string
}

// split_label splits a `places` or `named` entry written as `label: path`.
fn split_label(entry string) (string, string) {
	if entry.contains(': ') {
		return entry.all_before(': ').trim_space(), entry.all_after(': ').trim_space()
	}
	return 'unlabelled', entry
}

// shape_variants returns the exact name of a shape and its malformed forms: each field empty,
// each field dropped with the separator before it, every field dropped, a digit field with a
// letter, with a leading zero and with trailing text, and the whole name with trailing text.
fn shape_variants(s Shape) []string {
	mut fields := []string{}
	mut rest := s.shape
	for rest.contains('{') && rest.contains('}') {
		fields << rest.all_after('{').all_before('}')
		rest = rest.all_after('}')
	}
	fill := fn [s] (shape string, overrides map[string]string) string {
		mut out := shape
		for field, value in s.values {
			out = out.replace('{${field}}', overrides[field] or { value })
		}
		return out
	}
	drop := fn (shape string, field string) string {
		at := shape.index('{${field}}') or { return shape }
		end := at + field.len + 2
		if at > 0 && !shape[at - 1].is_alnum() {
			return shape[..at - 1] + shape[end..]
		}
		if end < shape.len && !shape[end].is_alnum() {
			return shape[..at] + shape[end + 1..]
		}
		return shape[..at] + shape[end..]
	}
	mut names := [fill(s.shape, map[string]string{})]
	mut bare := s.shape
	for field in fields {
		value := s.values[field] or { '' }
		names << fill(s.shape, {
			field: ''
		})
		names << fill(drop(s.shape, field), map[string]string{})
		bare = drop(bare, field)
		if value != '' && value.bytes().all(it.is_digit()) {
			names << fill(s.shape, {
				field: 'x' + value
			})
			names << fill(s.shape, {
				field: '0' + value
			})
			names << fill(s.shape, {
				field: value + 'x'
			})
		}
	}
	names << bare
	names << names[0] + '.bak'
	mut unique := []string{}
	for name in names {
		if name != '' && name !in unique {
			unique << name
		}
	}
	return unique
}

struct Outcome {
mut:
	rc      int
	present bool
	removed []string
	created []string
	escaped []string
	output  []string
	skipped string
}

fn fail(msg string) {
	eprintln('vprobe: ${msg}')
	exit(2)
}

fn quoted(s string) string {
	return "'" + s.replace("'", "'\\''") + "'"
}

fn is_root() bool {
	$if windows {
		return false
	} $else {
		return os.getuid() == 0
	}
}

fn load_spec(path string) Spec {
	text := os.read_file(path) or {
		fail('cannot read ${path}: ${err}')
		return Spec{}
	}
	spec := json2.decode[Spec](text) or {
		fail('cannot parse ${path}: ${err}')
		return Spec{}
	}
	return spec
}

// own_work_path keeps the default work folder this run made, so that every exit can remove it:
// `fail` exits from many places, and V's `exit` runs no `defer`. A static variable stands in for
// a global, which would need `-enable-globals`; V allows one only in an unsafe function.
@[unsafe]
fn own_work_path(set string) string {
	mut static path := ''
	if set != '' {
		path = set
	}
	return path
}

// remove_own_work removes the default work folder, if this run made one; `at_exit` runs it on
// every exit and on the return from main. It moves to the folder's parent first: Windows cannot
// remove the current folder. A folder the spec names is never recorded, so it is never removed.
fn remove_own_work() {
	path := unsafe { own_work_path('') }
	if path == '' {
		return
	}
	os.chdir(os.dir(path)) or {}
	remove_tree(path)
}

// temp_parent returns the temp folder the default work folder is made in: `TMPDIR` when it is set
// and not empty, else `os.temp_dir()`. On Linux and Windows that is what `os.temp_dir()` returns
// already; on macOS `os.temp_dir()` is always /tmp, shared by every account, while the system
// sets `TMPDIR` to a folder of this account's own.
fn temp_parent() string {
	$if macos {
		t := os.getenv('TMPDIR')
		if t != '' {
			return t
		}
	}
	return os.temp_dir()
}

// make_default_work makes the work folder for a spec that names none: a new folder in the temp
// folder named `<prefix>_<pid>_<16 hex>`, mode 700 where the system has modes (Windows ignores
// it). `os.mkdir` fails when anything is already at that path, so nothing planted there is
// used. `remove_own_work` removes it when vprobe exits. The temp folder is resolved once, as the
// system reads it: one absolute path with no link and no `..`, so moving into the folder,
// removing it and `{work}` in a command all name the same folder. A relative temp folder (vprobe
// works inside its folder) and `..` after a link (a shell's `cd` removes it by text) did not.
fn make_default_work(prefix string) string {
	// bytes, not read: read's signature changed between V releases, bytes did not.
	suffix := rand.bytes(8) or {
		fail('cannot read random bytes: ${err}')
		return ''
	}
	path := os.join_path(os.real_path(temp_parent()), '${prefix}_${os.getpid()}_${suffix.hex()}')
	os.mkdir(path, mode: 0o700) or { fail('cannot make the work folder ${path}: ${err}') }
	unsafe { own_work_path(path) }
	at_exit(remove_own_work) or {
		remove_tree(path)
		fail('cannot arrange to remove the work folder at exit: ${err}')
	}
	return path
}

// claim_work makes `work` ready for the folders vprobe puts in it (`what`): it must be new,
// empty, or one vprobe made, which holds the marker `.vprobe-work`, since vprobe deletes those
// folders. Anything else stops the run with exit 2.
fn claim_work(work string, what string) {
	marker := os.join_path(work, '.vprobe-work')
	if os.exists(work) {
		entries := os.ls(work) or { ['?'] }
		if entries.len > 0 && !os.exists(marker) {
			fail('the work folder ${work} is not empty and was not made by vprobe. Name a new or empty folder: vprobe deletes ${what} inside it.')
		}
	}
	os.mkdir_all(work) or { fail('cannot make ${work}: ${err}') }
	if !os.exists(marker) {
		os.write_file(marker, '') or { fail('cannot write in ${work}: ${err}') }
	}
}

// new_ctx makes the work folder ready and moves into it. A relative `work` names the folder of
// that name in the folder vprobe was started in: once it exists, and before vprobe moves into
// it, it is resolved to the full path as the system reads it (no link, no `..`), like the
// default folder. Kept relative, it would point one folder down after the move. An absolute
// `work` is used as given.
fn new_ctx(spec Spec) Ctx {
	given := if spec.work != '' {
		spec.work
	} else {
		make_default_work('vprobe')
	}
	claim_work(given, '`root` and `template`')
	work := if os.is_abs_path(given) { given } else { os.real_path(given) }
	mut uid := 0
	mut gid := 0
	root_mode := is_root()
	if root_mode {
		if spec.user == '' {
			fail('started as root: the spec needs "user", the account that owns the tree')
		}
		u := os.exec(['id', '-u', spec.user])
		g := os.exec(['id', '-g', spec.user])
		uid_text := u.output.trim_space()
		gid_text := g.output.trim_space()
		if u.exit_code != 0 || g.exit_code != 0 || uid_text == '' || gid_text == ''
			|| !uid_text.bytes().all(it.is_digit()) || !gid_text.bytes().all(it.is_digit()) {
			fail('no such user: ${spec.user}')
		}
		uid = uid_text.int()
		gid = gid_text.int()
		if uid == 0 {
			fail('"user" is root: name the ordinary account that owns the tree')
		}
		os.exec(['chmod', '755', work])
	}
	os.chdir(work) or {}
	return Ctx{
		spec:      spec
		work:      work
		root:      os.join_path(work, 'root')
		template:  os.join_path(work, 'template')
		root_mode: root_mode
		uid:       uid
		gid:       gid
	}
}

fn (c Ctx) set_env() {
	for name, value in c.spec.env {
		os.setenv(name, value.replace('{root}', c.root), true)
	}
}

fn (c Ctx) expand(cmd string, bin string) string {
	return cmd.replace('{bin}', bin).replace('{root}', c.root).replace('{work}', c.work)
}

fn (c Ctx) own(path string) {
	if c.root_mode {
		os.exec(['chown', '-Rh', '${c.uid}:${c.gid}', path])
	}
}

fn (c Ctx) script_for(tag string) string {
	return os.join_path(c.work, 'run_${tag}.sh')
}

// run runs `cmd` as `account` and returns its exit code and output. On Windows there is one account.
fn (c Ctx) run(account string, cmd string, tag string) os.Result {
	$if windows {
		return run_limited(cmd)
	} $else {
		script := c.script_for(tag)
		os.write_file(script, '#!/bin/sh\n${cmd}\n') or {
			return os.Result{
				exit_code: 125
				output:    'cannot write ${script}: ${err}'
			}
		}
		os.chmod(script, 0o755) or {}
		if c.root_mode && account == 'user' {
			return os.exec(['timeout', '-k', '10', '${limit_secs}', 'setpriv', '--reuid=${c.uid}',
				'--regid=${c.gid}', '--init-groups', 'sh', script])
		}
		return os.exec(['timeout', '-k', '10', '${limit_secs}', 'sh', script])
	}
}

fn remove_tree(path string) {
	$if windows {
		os.rmdir_all(path) or {}
	} $else {
		os.exec(['rm', '-rf', path])
	}
}

fn copy_tree(from string, to string) {
	$if windows {
		os.cp_all(from, to, true) or { fail('cannot copy ${from}: ${err}') }
	} $else {
		os.mkdir_all(to) or {}
		res := os.exec(['cp', '-a', '${from}/.', '${to}/'])
		if res.exit_code != 0 {
			fail('cannot copy ${from}: ${res.output}')
		}
	}
}

// prepare builds the template tree once, with the head build, at the path every cell will use.
fn (c Ctx) prepare() {
	remove_tree(c.root)
	remove_tree(c.template)
	if c.spec.prepare == '' {
		return
	}
	os.mkdir_all(c.root) or { fail('cannot make ${c.root}: ${err}') }
	c.own(c.root)
	c.set_env()
	res := c.run('user', c.expand(c.spec.prepare, c.spec.head), 'prepare')
	if res.exit_code != 0 {
		fail('prepare failed (exit ${res.exit_code}):\n${res.output}')
	}
	os.mv(c.root, c.template) or { fail('cannot keep the template: ${err}') }
}

// fresh puts a new copy of the tree at the root and runs `setup` in it.
fn (c Ctx) fresh(bin string) string {
	remove_tree(c.root)
	if os.is_dir(c.template) {
		copy_tree(c.template, c.root)
	} else {
		os.mkdir_all(c.root) or { return 'cannot make ${c.root}: ${err}' }
		c.own(c.root)
	}
	out_dir := os.join_path(c.root, outside)
	if !os.is_dir(out_dir) {
		os.mkdir_all(os.join_path(out_dir, 'dir')) or {}
		os.write_file(os.join_path(out_dir, 'victim.txt'), 'victim') or {}
		os.write_file(os.join_path(out_dir, 'dir', 'child.txt'), 'child') or {}
		c.own(out_dir)
	}
	c.set_env()
	if c.spec.setup != '' {
		res := c.run('user', c.expand(c.spec.setup, bin), 'setup')
		if res.exit_code != 0 {
			return 'setup failed (exit ${res.exit_code}): ${first_line(res.output)}'
		}
	}
	return ''
}

fn first_line(text string) string {
	for line in text.split_into_lines() {
		if line.trim_space() != '' {
			return line.trim_space()
		}
	}
	return ''
}

fn snapshot(root string) map[string]string {
	mut out := map[string]string{}
	walk_tree(root, '', mut out)
	return out
}

fn walk_tree(root string, rel string, mut out map[string]string) {
	dir := if rel == '' { root } else { os.join_path(root, rel) }
	names := os.ls(dir) or {
		out[rel + '/?'] = 'unreadable'
		return
	}
	for name in names {
		child := if rel == '' { name } else { rel + '/' + name }
		full := os.join_path(root, child)
		if os.is_link(full) {
			out[child] = 'l'
		} else if os.is_dir(full) {
			out[child] = 'd'
			walk_tree(root, child, mut out)
		} else {
			out[child] = 'f'
		}
	}
}

fn minus(a []string, b []string) []string {
	mut set := map[string]bool{}
	for x in b {
		set[x] = true
	}
	mut out := []string{}
	for x in a {
		if !set[x] {
			out << x
		}
	}
	return out
}

fn sample(list []string, n int) string {
	if list.len <= n {
		return list.join(', ')
	}
	return list[..n].join(', ') + ' ... (+${list.len - n} more)'
}

fn under(path string, prefix string) bool {
	return path == prefix || path.starts_with(prefix + '/')
}

// make_owned_dirs makes `path` and returns the topmost folder it had to create, or ''.
fn (c Ctx) make_owned_dirs(path string) string {
	mut first_missing := ''
	mut p := path
	for p.len > c.root.len && !os.exists(p) {
		first_missing = p
		p = os.dir(p)
	}
	os.mkdir_all(path) or {}
	if first_missing != '' {
		c.own(first_missing)
	}
	return first_missing
}

fn (c Ctx) place_object(object string, kind string) ! {
	if os.exists(object) || os.is_link(object) {
		return error('something is already at that path')
	}
	match kind {
		'own_file', 'other_file', 'root_file' {
			os.write_file(object, 'probe')!
		}
		'own_dir', 'other_dir', 'root_dir' {
			os.mkdir_all(object)!
			os.write_file(os.join_path(object, 'child.txt'), 'probe')!
		}
		'own_empty_dir' {
			os.mkdir_all(object)!
		}
		'link_to_file', 'link_to_dir', 'other_link_to_file', 'other_link_to_dir' {
			target := os.join_path(c.root, outside, if kind.ends_with('link_to_dir') {
				'dir'
			} else {
				'victim.txt'
			})
			if kind.starts_with('other_') {
				// Made by root and handed over: the link is the other account's, what it points to
				// is not. The owner is checked below, since `chown -h` is not reliable everywhere.
				os.symlink(target, object)!
				os.exec(['chown', '-h', '${other_uid}:${other_uid}', object])
			} else if c.root_mode {
				// Made as the user: `chown -h` leaves the owner of a link to a folder unchanged on
				// some systems (uutils coreutils) and still exits 0.
				res := os.exec(['setpriv', '--reuid=${c.uid}', '--regid=${c.gid}', '--init-groups',
					'ln', '-s', target, object])
				if res.exit_code != 0 {
					return error('ln -s as the user failed: ${first_line(res.output)}')
				}
			} else {
				os.symlink(target, object)!
			}
		}
		else {
			return error('unknown kind ${kind}')
		}
	}
	if !c.root_mode {
		return
	}
	wanted := if kind.starts_with('other_') {
		other_uid
	} else if kind.starts_with('root_') {
		0
	} else {
		c.uid
	}
	if !kind.contains('link_') {
		group := if wanted == c.uid { c.gid } else { wanted }
		os.exec(['chown', '-R', '${wanted}:${group}', object])
	}
	// A cell whose object has the wrong owner would report a difference that is the probe's.
	st := os.lstat(object)!
	if int(st.uid) != wanted {
		return error('its owner is uid ${st.uid}, wanted ${wanted}')
	}
}

fn object_rel(cell Cell) string {
	target := cell.target.replace('\\', '/').trim_right('/')
	if cell.named {
		return target
	}
	return target + '/zz_probe_' + cell.kind
}

fn (c Ctx) run_cell(bin string, cell Cell) Outcome {
	problem := c.fresh(bin)
	if problem != '' {
		return Outcome{
			skipped: problem
		}
	}
	rel := object_rel(cell)
	mut made_above := ''
	if cell.kind != 'none' {
		object := os.join_path(c.root, rel)
		created := c.make_owned_dirs(os.dir(object))
		if created != '' {
			made_above = created[c.root.len..].replace('\\', '/').trim_left('/')
		}
		c.place_object(object, cell.kind) or {
			return Outcome{
				skipped: 'not placed: ${err}'
			}
		}
	}
	before := snapshot(c.root)
	res := c.run(cell.account, c.expand(c.spec.cmd, bin), 'cmd')
	after := snapshot(c.root)
	mut o := Outcome{
		rc:      res.exit_code
		present: rel in after
	}
	mut gone := minus(before.keys(), after.keys())
	mut made := minus(after.keys(), before.keys())
	gone.sort()
	made.sort()
	for path in gone {
		if under(path, outside) {
			o.escaped << '-' + path
		} else if made_above != '' && under(path, made_above) && under(rel, path) {
			// A folder the probe itself made above the object: the control run never had it.
			continue
		} else if cell.kind == 'none' || !under(path, rel) {
			o.removed << path
		}
	}
	for path in made {
		if under(path, outside) {
			o.escaped << '+' + path
		} else {
			o.created << path
		}
	}
	for line in res.output.split_into_lines() {
		if line.trim_space() != '' {
			o.output << line.replace(c.root, '{root}')
		}
	}
	return o
}

fn cell_key(build string, cell Cell) string {
	// `named` is part of the key: a place and a name may share one path.
	return '${build}|${cell.account}|${cell.named}|${cell.target}|${cell.kind}'
}

fn state(o Outcome) string {
	if o.skipped != '' {
		return 'skipped'
	}
	return if o.present { 'kept' } else { 'removed' }
}

fn cmd_matrix(spec Spec, show_all bool) int {
	if spec.base == '' || spec.head == '' || spec.cmd == '' {
		fail('matrix needs base, head and cmd')
	}
	c := new_ctx(spec)
	mut kinds := user_kinds.clone()
	mut accounts := ['user']
	if c.root_mode {
		kinds << root_kinds
		accounts << 'root'
	}
	if spec.kinds.len > 0 {
		kinds = kinds.filter(it in spec.kinds)
	}
	if spec.accounts.len > 0 {
		accounts = accounts.filter(it in spec.accounts)
	}
	// A spec that asks only for what cannot run here must not end as "nothing flagged".
	if accounts.len == 0 {
		fail('none of the accounts in the spec can run here: `root` needs the probe started as root')
	}
	if kinds.len == 0 && spec.places.len + spec.named.len + spec.shapes.len > 0 {
		fail('none of the kinds in the spec can run here: the other-owner kinds need the probe started as root')
	}
	mut control_problems := 0
	mut cells := []Cell{}
	for account in accounts {
		cells << Cell{
			target:  '(nothing placed)'
			kind:    'none'
			account: account
		}
		for entry in spec.places {
			label, place := split_label(entry)
			for kind in kinds {
				cells << Cell{
					target:  place
					label:   label
					kind:    kind
					account: account
				}
			}
		}
		mut named := spec.named.clone()
		for shape in spec.shapes {
			label := if shape.label != '' { shape.label } else { 'unlabelled' }
			for variant in shape_variants(shape) {
				named << '${label}: ${shape.at.trim_right('/')}/${variant}'
			}
		}
		for entry in named {
			label, name := split_label(entry)
			for kind in kinds {
				cells << Cell{
					target:  name
					label:   label
					named:   true
					kind:    kind
					account: account
				}
			}
		}
	}
	c.prepare()
	mut results := map[string]Outcome{}
	for build in ['base', 'head'] {
		bin := if build == 'base' { spec.base } else { spec.head }
		for cell in cells {
			results[cell_key(build, cell)] = c.run_cell(bin, cell)
		}
	}
	println('# place matrix: ${cells.len} cells, each run with the base build and the head build')
	if c.root_mode {
		println('Accounts: user (${spec.user}) and root with the same environment (HOME kept).')
	} else {
		println('NOT RUN: the other-owner kinds (${root_kinds.join(', ')}) and the root account.')
		println('Those rows are unverified. On Linux or WSL start the probe as root (`wsl -u root`).')
	}
	println('')
	println('## Control runs (nothing placed)')
	for account in accounts {
		control := Cell{
			target:  '(nothing placed)'
			kind:    'none'
			account: account
		}
		b := results[cell_key('base', control)]
		h := results[cell_key('head', control)]
		if b.skipped != '' || h.skipped != '' {
			println('- ${account}: NOT RUN: ${if h.skipped != '' { h.skipped } else { b.skipped }}')
			control_problems++
			continue
		}
		println('- ${account}: base exit ${b.rc}, removed ${b.removed.len} paths; head exit ${h.rc}, removed ${h.removed.len} paths')
		if b.rc != h.rc {
			println('  - DIFF exit: base ${b.rc}, head ${h.rc}')
			control_problems++
		}
		head_keeps := minus(b.removed, h.removed)
		head_removes := minus(h.removed, b.removed)
		if head_keeps.len > 0 {
			println('  - head KEEPS ${head_keeps.len} that base removed: ${sample(head_keeps, 8)}')
		}
		if head_removes.len > 0 {
			println('  - head REMOVES ${head_removes.len} that base kept: ${sample(head_removes, 8)}')
		}
		if h.rc != 0 {
			println('  - head output: ${sample(h.output, 3)}')
		}
	}
	println('')
	mut rows := []string{}
	mut row_targets := map[string][]string{}
	mut flagged := 0
	mut details := []string{}
	mut claims := []string{}
	mut claim_cells := map[string]string{}
	mut claim_counts := map[string]int{}
	mut same := 0
	mut skipped := []string{}
	for cell in cells {
		if cell.kind == 'none' {
			continue
		}
		b := results[cell_key('base', cell)]
		h := results[cell_key('head', cell)]
		label := '${cell.account} | ${cell.label} | ${cell.target} | ${cell.kind}'
		if b.skipped != '' || h.skipped != '' {
			skipped << '${label}: ${if h.skipped != '' { h.skipped } else { b.skipped }}'
			continue
		}
		control := Cell{
			target:  '(nothing placed)'
			kind:    'none'
			account: cell.account
		}
		bc := results[cell_key('base', control)]
		hc := results[cell_key('head', control)]
		head_kept_more := minus(hc.removed, h.removed)
		head_removed_more := minus(h.removed, hc.removed)
		base_kept_more := minus(bc.removed, b.removed)
		base_removed_more := minus(b.removed, bc.removed)
		mut flags := []string{}
		if b.present != h.present {
			flags << 'DIFF object: base ${state(b)}, head ${state(h)}'
		}
		if b.rc != h.rc {
			flags << 'DIFF exit: base ${b.rc}, head ${h.rc}'
		} else if h.rc != 0 {
			flags << 'FAILS on both (exit ${h.rc})'
		}
		if h.escaped.len > 0 {
			flags << 'ESCAPE: ${sample(h.escaped, 4)}'
		}
		if head_kept_more.len > 0 && head_kept_more.join('|') != base_kept_more.join('|') {
			flags << 'DIFF others: head keeps paths its control run removed'
		}
		if head_removed_more.len > 0 && head_removed_more.join('|') != base_removed_more.join('|') {
			flags << 'DIFF others: head removes paths its control run kept'
		}
		// A line that names the object, or the place it was put in, is a claim about it.
		name := object_rel(cell).all_after_last('/')
		place := '{root}/' + cell.target.replace('\\', '/').trim_right('/')
		for line in h.output {
			if line.contains(name) || (!cell.named && line.contains(place)) {
				claim := '`${line}` -> object ${state(h)}'
				if claim !in claims {
					claims << claim
					claim_cells[claim] = label
				}
				claim_counts[claim]++
			}
		}
		if flags.len == 0 {
			same++
			if !show_all {
				continue
			}
			flags << 'same'
		} else {
			flagged++
		}
		// Cells that end the same way for one account and kind share a row.
		row := '| ${cell.account} | ${cell.label} | ${cell.kind} | ${b.rc} ${state(b)} | ${h.rc} ${state(h)} | ${flags.join('; ')} |'
		if row in row_targets {
			row_targets[row] << cell.target
			continue
		}
		rows << row
		row_targets[row] = [cell.target]
		if flags == ['same'] {
			continue
		}
		details << '### ${label}'
		// Only the lines this cell adds to its control run's output.
		head_says := minus(h.output, hc.output)
		base_says := minus(b.output, bc.output)
		if head_says.len > 0 {
			details << '- head says: ${sample(head_says, 3)}'
		}
		if base_says.len > 0 {
			details << '- base says: ${sample(base_says, 2)}'
		}
		if head_kept_more.len > 0 {
			details << '- head keeps, though its control run removed them: ${sample(head_kept_more, 5)}'
		}
		if head_removed_more.len > 0 {
			details << '- head removes, though its control run kept them: ${sample(head_removed_more, 5)}'
		}
	}
	println('## Cells that differ (${flagged} flagged, ${same} same)')
	println('One disposition per row. A row is one account, one kind of place and one kind of object.')
	if cells.any(it.label == 'unlabelled') {
		println('WARNING: some places have no label (`private: path`, `shared: path`). Their rows mix kinds of place, so no single disposition can cover them: label them and rerun.')
	}
	println('')
	println('| account | place kind | object kind | base: exit, object | head: exit, object | verdict | targets |')
	println('|---|---|---|---|---|---|---|')
	for row in rows {
		println('${row} ${row_targets[row].join(', ')} |')
	}
	println('')
	if details.len > 0 {
		println('## Details (the first cell of each row)')
		for line in details {
			println(line)
		}
		println('')
	}
	if claims.len > 0 {
		println('## What the head output says about the object or its place, against the final state')
		println('A line that says "wiped" over an object that was kept, or "kept" over one that is gone, is a false claim.')
		for line in claims {
			println('- ${line} (${claim_counts[line]} cells, first: ${claim_cells[line]})')
		}
		println('')
	}
	if skipped.len > 0 {
		println('## Skipped cells (unverified)')
		for line in skipped {
			println('- ${line}')
		}
	}
	remove_tree(c.root)
	// A cell that did not run is not a clean cell.
	return if flagged > 0 || skipped.len > 0 || control_problems > 0 { 1 } else { 0 }
}

// run_limited runs a command from the spec and returns its exit code and output. Every spec
// command runs here, except `Ctx.run`'s, which carry the same `timeout` in their own call. One
// still running after `limit_secs` is ended together with the processes it started (`v` ->
// vtest -> the test program, a C compiler), and the result is exit 124 with the output so far
// (137 when `timeout` had to send SIGKILL). On Linux and macOS the command runs as `sh -c` under
// `timeout`, which sends SIGTERM to the command's process group (the command and what it started)
// after `limit_secs`, and SIGKILL 10 s later if the command is still there: to the whole group with
// GNU coreutils, to the command's own process only with uutils, so a process that ignores SIGTERM
// can be left (see the header). On Windows a Job Object (`run_limited_windows`).
fn run_limited(cmd string) os.Result {
	$if windows {
		return run_limited_windows(cmd, limit_secs * 1000)
	} $else {
		return os.exec(['timeout', '-k', '10', '${limit_secs}', 'sh', '-c', cmd])
	}
}

fn exec_one(cmd string) os.Result {
	return run_limited(cmd)
}

// The parts of the Job Object API `run_limited_windows` uses. The job functions are looked up in
// kernel32 when vprobe runs: tcc, which `v run` uses by default, does not link them. The structs
// mirror the C layout (JOBOBJECT_EXTENDED_LIMIT_INFORMATION,
// JOBOBJECT_BASIC_ACCOUNTING_INFORMATION, STARTUPINFOW, PROCESS_INFORMATION) field for field.
fn C.ResumeThread(voidptr) u32

// The functions return a Win32 BOOL, an int that is non-zero on success.
type CreateJobFn = fn (voidptr, voidptr) voidptr

type SetJobFn = fn (voidptr, int, voidptr, u32) int

type AssignJobFn = fn (voidptr, voidptr) int

type TerminateJobFn = fn (voidptr, u32) int

type QueryJobFn = fn (voidptr, int, voidptr, u32, voidptr) int

struct JobApi {
	create    CreateJobFn    = unsafe { nil }
	set       SetJobFn       = unsafe { nil }
	assign    AssignJobFn    = unsafe { nil }
	terminate TerminateJobFn = unsafe { nil }
	query     QueryJobFn     = unsafe { nil }
}

fn kernel32(name &char) voidptr {
	$if windows {
		return C.GetProcAddress(C.GetModuleHandleA(c'kernel32.dll'), name)
	} $else {
		return unsafe { nil }
	}
}

// job_api returns the job functions, or none when one of them is missing.
fn job_api() ?JobApi {
	create := kernel32(c'CreateJobObjectW')
	set := kernel32(c'SetInformationJobObject')
	assign := kernel32(c'AssignProcessToJobObject')
	terminate := kernel32(c'TerminateJobObject')
	query := kernel32(c'QueryInformationJobObject')
	if create == unsafe { nil } || set == unsafe { nil } || assign == unsafe { nil }
		|| terminate == unsafe { nil } || query == unsafe { nil } {
		return none
	}
	return JobApi{
		create:    unsafe { CreateJobFn(create) }
		set:       unsafe { SetJobFn(set) }
		assign:    unsafe { AssignJobFn(assign) }
		terminate: unsafe { TerminateJobFn(terminate) }
		query:     unsafe { QueryJobFn(query) }
	}
}

// The SIZE_T and ULONG_PTR fields are pointer-sized, so they are written as voidptr.
struct JobLimits {
mut:
	per_process_user_time_limit i64
	per_job_user_time_limit     i64
	limit_flags                 u32
	minimum_working_set_size    voidptr
	maximum_working_set_size    voidptr
	active_process_limit        u32
	affinity                    voidptr
	priority_class              u32
	scheduling_class            u32
	io_counters                 [6]u64
	process_memory_limit        voidptr
	job_memory_limit            voidptr
	peak_process_memory_used    voidptr
	peak_job_memory_used        voidptr
}

struct JobAccounting {
	total_user_time            i64
	total_kernel_time          i64
	this_period_user_time      i64
	this_period_kernel_time    i64
	total_page_fault_count     u32
	total_processes            u32
	active_processes           u32
	total_terminated_processes u32
}

struct WinStartup {
mut:
	cb                 u32
	lp_reserved        voidptr
	lp_desktop         voidptr
	lp_title           voidptr
	dw_x               u32
	dw_y               u32
	dw_x_size          u32
	dw_y_size          u32
	dw_x_count_chars   u32
	dw_y_count_chars   u32
	dw_fill_attributes u32
	dw_flags           u32
	w_show_window      u16
	cb_reserved2       u16
	lp_reserved2       voidptr
	h_std_input        voidptr
	h_std_output       voidptr
	h_std_error        voidptr
}

struct WinProcess {
mut:
	h_process     voidptr
	h_thread      voidptr
	dw_process_id u32
	dw_thread_id  u32
}

struct WinSecurity {
mut:
	n_length               u32
	lp_security_descriptor voidptr
	b_inherit_handle       bool
}

// read_pipe reads `handle` until every process holding its other end has exited or been ended.
fn read_pipe(handle voidptr) string {
	$if windows {
		mut out := []u8{}
		mut buf := []u8{len: 4096}
		for {
			mut got := u32(0)
			ok := C.ReadFile(handle, buf.data, u32(buf.len), voidptr(&got), unsafe { nil })
			if !ok || got == 0 {
				break
			}
			out << buf[..int(got)]
		}
		return out.bytestr()
	} $else {
		return ''
	}
}

// job_active is the number of processes still running in `job`, or -1 when it cannot be read.
fn job_active(api JobApi, job voidptr) int {
	mut acct := JobAccounting{}
	// 1: JobObjectBasicAccountingInformation
	if api.query(job, 1, voidptr(&acct), u32(sizeof(JobAccounting)), unsafe { nil }) != 0 {
		return int(acct.active_processes)
	}
	return -1
}

// run_limited_windows runs `cmd` as `os.execute` does (`cmd /s /c "..."`, stdout and stderr in one
// pipe, `./` read as `.\`), inside a Job Object of its own, so everything the command starts is
// in the job. The run ends when no process of the job is left, as `os.execute` ends when nobody
// holds the pipe. After `limit_ms` the whole job is ended and the result is exit 124. The job
// also ends everything in it if vprobe itself dies. If the job cannot take the process (an old
// Windows, or a parent job that forbids it), the tree is ended with `taskkill /T /F` instead, and
// a process that left the tree while holding the pipe keeps the run waiting until it exits.
// It runs `&&` and `||`, which some V builds' `os.execute` refuses, and it does not decode UTF-16
// output as `os.execute` does.
fn run_limited_windows(cmd string, limit_ms int) os.Result {
	$if windows {
		mut sa := WinSecurity{
			n_length:         u32(sizeof(WinSecurity))
			b_inherit_handle: true
		}
		mut rd := unsafe { nil }
		mut wr := unsafe { nil }
		if !C.CreatePipe(voidptr(&rd), voidptr(&wr), voidptr(&sa), 0) {
			return os.Result{
				exit_code: int(C.GetLastError())
				output:    'vprobe: CreatePipe failed'
			}
		}
		C.SetHandleInformation(rd, C.HANDLE_FLAG_INHERIT, 0)
		api := job_api() or { JobApi{} }
		mut job := unsafe { nil }
		if api.create != unsafe { nil } {
			job = api.create(unsafe { nil }, unsafe { nil })
		}
		if job != unsafe { nil } {
			mut limits := JobLimits{
				limit_flags: 0x2000 // JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE
			}
			// 9: JobObjectExtendedLimitInformation
			api.set(job, 9, voidptr(&limits), u32(sizeof(JobLimits)))
		}
		mut si := WinStartup{
			cb:           u32(sizeof(WinStartup))
			dw_flags:     u32(C.STARTF_USESTDHANDLES)
			h_std_output: wr
			h_std_error:  wr
		}
		mut pi := WinProcess{}
		line := 'cmd /s /c "${cmd.replace('./', '.\\')}"'
		mut expanded := []u16{len: 32768}
		C.ExpandEnvironmentStringsW(line.to_wide(), expanded.data, 32768)
		// 0x4: CREATE_SUSPENDED, so the job holds the process before it can start anything.
		created := C.CreateProcessW(unsafe { nil }, expanded.data, unsafe { nil }, unsafe { nil },
			true, u32(C.CREATE_NO_WINDOW) | 0x4, unsafe { nil }, unsafe { nil }, voidptr(&si),
			voidptr(&pi))
		C.CloseHandle(wr)
		if !created {
			code := int(C.GetLastError())
			C.CloseHandle(rd)
			if job != unsafe { nil } {
				C.CloseHandle(job)
			}
			return os.Result{
				exit_code: code
				output:    'vprobe: CreateProcess failed (${code}): ${cmd}'
			}
		}
		in_job := job != unsafe { nil } && api.assign(job, pi.h_process) != 0
		C.ResumeThread(pi.h_thread)
		reader := spawn read_pipe(rd)
		watch := time.new_stopwatch()
		mut timed_out := false
		for {
			// 0: WAIT_OBJECT_0, the command's own process has exited.
			exited := C.WaitForSingleObject(pi.h_process, 20) == 0
			active := if in_job { job_active(api, job) } else { -1 }
			done := if active >= 0 { active == 0 } else { exited }
			if done {
				break
			}
			if watch.elapsed().milliseconds() >= limit_ms {
				timed_out = true
				if in_job {
					api.terminate(job, 124)
				} else {
					os.exec(['taskkill', '/T', '/F', '/PID', '${pi.dw_process_id}'])
				}
				break
			}
			if exited {
				// Processes it started are still running: wait for them, still under the limit.
				time.sleep(10 * time.millisecond)
			}
		}
		// The exit code is read once the process object says it has ended, not from the job's count.
		C.WaitForSingleObject(pi.h_process, 10000)
		output := reader.wait()
		mut exit_code := u32(0)
		C.GetExitCodeProcess(pi.h_process, voidptr(&exit_code))
		C.CloseHandle(pi.h_process)
		C.CloseHandle(pi.h_thread)
		C.CloseHandle(rd)
		if job != unsafe { nil } {
			C.CloseHandle(job)
		}
		if timed_out {
			return os.Result{
				exit_code: 124
				output:    output + '\nvprobe: ended after ${limit_ms / 1000} s, with every process it started\n'
			}
		}
		return os.Result{
			exit_code: int(i32(exit_code))
			output:    output
		}
	} $else {
		return os.exec(['sh', '-c', cmd])
	}
}

struct ActorRuns {
mut:
	runs    int
	failed  int
	first   string
	reached bool
}

// act runs `cmd` again and again until the copies are done, and counts its failures.
fn act(cmd string, stop string) ActorRuns {
	mut a := ActorRuns{}
	for !os.exists(stop) {
		res := run_limited(cmd)
		a.runs++
		if res.exit_code != 0 {
			a.failed++
			if a.first == '' {
				a.first = first_line(res.output)
			}
		}
	}
	return a
}

// act_in_pause waits until the program under test stops at its `{pause}` point, runs `cmd` once,
// and lets the program go on.
fn act_in_pause(cmd string, at string, go_on string, stop string) ActorRuns {
	mut a := ActorRuns{}
	for !os.exists(stop) {
		if os.exists(at) {
			a.reached = true
			res := run_limited(cmd)
			a.runs++
			if res.exit_code != 0 {
				a.failed++
				a.first = first_line(res.output)
			}
			os.write_file(go_on, '') or {}
			return a
		}
		time.sleep(2 * time.millisecond)
	}
	return a
}

fn digits_folded(line string) string {
	mut out := []u8{}
	mut in_digits := false
	for ch in line.bytes() {
		if ch.is_digit() {
			if !in_digits {
				out << `#`
			}
			in_digits = true
		} else {
			in_digits = false
			out << ch
		}
	}
	return out.bytestr()
}

// build_with_edits applies the spec's edits to their files, runs `build`, and restores the files:
// the program that `build` produces keeps the edits, the source tree does not.
fn build_with_edits(spec Spec, pause_code string) {
	if spec.build == '' {
		fail('"edits" need "build", the command that builds the program from the edited files')
	}
	// Read every file before writing anything, so a file that cannot be read leaves no backup.
	mut originals := map[string]string{}
	for e in spec.edits {
		if e.file !in originals {
			if os.exists(e.file + '.vprobe-orig') {
				fail('${e.file}.vprobe-orig exists: an earlier run stopped half way. Copy it back over ${e.file}, delete it, then rerun.')
			}
			text := os.read_file(e.file) or {
				fail('cannot read ${e.file}: ${err}')
				return
			}
			originals[e.file] = text
		}
	}
	for file, text in originals {
		os.write_file(file + '.vprobe-orig', text) or { fail('cannot write the backup: ${err}') }
	}
	mut problem := ''
	for e in spec.edits {
		current := os.read_file(e.file) or { '' }
		mut lines := current.split('\n')
		if e.line < 1 || e.line > lines.len || e.find == '' || lines[e.line - 1].count(e.find) != 1 {
			problem = '${e.file}:${e.line}: the text `${e.find}` is not on that line exactly once'
			break
		}
		lines[e.line - 1] = lines[e.line - 1].replace_once(e.find, e.replace.replace('{pause}',
			pause_code))
		os.write_file(e.file, lines.join('\n')) or { problem = 'cannot write ${e.file}: ${err}' }
	}
	mut built := os.Result{}
	if problem == '' {
		built = run_limited(spec.build)
	}
	for file, text in originals {
		restore_file(file, text)
	}
	if problem != '' {
		fail(problem)
	}
	if built.exit_code != 0 {
		fail('the build with the edits failed (exit ${built.exit_code}): ${sample(built.output.split_into_lines(), 6)}')
	}
}

fn cmd_race(spec Spec) int {
	if spec.head == '' || spec.cmd == '' {
		fail('race needs head and cmd (base is optional)')
	}
	c := new_ctx(spec)
	copies := if spec.copies > 0 { spec.copies } else { 2 }
	rounds := if spec.rounds > 0 { spec.rounds } else { 20 }
	stop := os.join_path(c.work, 'stop_actor')
	at := os.join_path(c.work, 'at_pause')
	go_on := os.join_path(c.work, 'go_on')
	if spec.edits.len > 0 {
		// The pause, as V statements: say "here", then wait for "go on" (bounded, so a run with
		// nobody answering still ends).
		// Raw strings: a Windows path holds backslashes.
		pause_code := "os.write_file(r'${at}', '') or {}\n\tfor vprobe_n := 0; vprobe_n < 3000000 && !os.exists(r'${go_on}'); vprobe_n++ {}\n\t"
		build_with_edits(spec, pause_code)
	}
	c.prepare()
	builds := if spec.base != '' { ['base', 'head'] } else { ['head'] }
	mut flagged := false
	println('# race: ${copies} copies at once, ${rounds} rounds per build')
	if spec.edits.len > 0 {
		println('The head build carries ${spec.edits.len} edit(s) from the spec; the source files were restored.')
	}
	for build in builds {
		bin := if build == 'base' { spec.base } else { spec.head }
		problem := c.fresh(bin)
		if problem != '' {
			fail(problem)
		}
		command := c.expand(spec.cmd, bin)
		$if !windows {
			os.write_file(c.script_for('race'), '#!/bin/sh\n${command}\n') or {}
		}
		// `run_limited` puts the limit around it.
		line := $if windows {
			command
		} $else {
			'sh ${quoted(c.script_for('race'))}'
		}
		// One copy alone, with nothing happening in the pause.
		os.rm(at) or {}
		os.write_file(go_on, '') or {}
		single := run_limited(line)
		mut alone := snapshot(c.root).keys()
		alone.sort()
		mut alone_lines := map[string]bool{}
		for text in single.output.split_into_lines() {
			if text.trim_space() != '' {
				alone_lines[digits_folded(text.replace(c.root, '{root}'))] = true
			}
		}
		mut odd_lines := map[string]int{}
		mut failing := 0
		mut differing := 0
		mut errors := map[string]int{}
		mut example := ''
		mut actor_runs := 0
		mut actor_failed := 0
		mut actor_first := ''
		mut pauses := 0
		mut printed := []string{}
		for round in 0 .. rounds {
			again := c.fresh(bin)
			if again != '' {
				fail(again)
			}
			os.rm(stop) or {}
			os.rm(at) or {}
			os.rm(go_on) or {}
			mut actors := []thread ActorRuns{}
			if spec.actor != '' {
				actors << spawn act(c.expand(spec.actor, bin), stop)
			}
			if spec.in_pause != '' {
				actors << spawn act_in_pause(c.expand(spec.in_pause, bin), at, go_on, stop)
			}
			mut threads := []thread os.Result{}
			for _ in 0 .. copies {
				threads << spawn exec_one(line)
			}
			results := threads.wait()
			os.write_file(stop, '') or {}
			for a in actors.wait() {
				actor_runs += a.runs
				actor_failed += a.failed
				if a.first != '' && actor_first == '' {
					actor_first = a.first
				}
				if a.reached {
					pauses++
				}
			}
			mut failed := false
			mut round_lines := []string{}
			for res in results {
				if res.exit_code != 0 {
					failed = true
					errors[digits_folded(first_line(res.output).replace(c.root, '{root}'))]++
				}
				for text in res.output.split_into_lines() {
					if text.trim_space() != '' {
						round_lines << digits_folded(text.replace(c.root, '{root}'))
					}
				}
				if round == 0 {
					for text in res.output.split_into_lines() {
						if text.trim_space() != '' && printed.len < 10 {
							printed << text.replace(c.root, '{root}')
						}
					}
				}
			}
			if failed {
				failing++
			}
			mut now := snapshot(c.root).keys()
			now.sort()
			missing := minus(alone, now)
			extra := minus(now, alone)
			if missing.len > 0 || extra.len > 0 {
				differing++
				if example == '' {
					example = 'missing: ${sample(missing, 4)}; extra: ${sample(extra, 4)}'
				}
			} else {
				// The tree ended as one copy alone leaves it, so a line that one copy alone never
				// prints (something kept, skipped, failed) describes a tree that is not there.
				for text in round_lines {
					if !alone_lines[text] {
						odd_lines[text]++
					}
				}
			}
		}
		println('')
		println('## ${build}: one copy alone exits ${single.exit_code}')
		println('- rounds with a failing copy: ${failing}/${rounds}')
		for text, count in errors {
			println('  - ${count}x `${text}`')
		}
		println('- rounds whose final tree differs from one copy alone: ${differing}/${rounds}')
		if example != '' {
			println('  - first: ${example}')
		}
		if odd_lines.len > 0 {
			println('- lines one copy alone never prints, in rounds that end with the tree one copy alone leaves:')
			for text, count in odd_lines {
				println('  - ${count}x `${text}`')
			}
			println('  - read each against the final tree: what it says was kept, skipped or failed is not what the tree shows')
		}
		if spec.actor != '' || spec.in_pause != '' {
			println('- the other party (actor, in_pause): ${actor_runs} runs, ${actor_failed} failed')
			if actor_first != '' {
				println('  - first failure: `${actor_first.replace(c.root, '{root}')}`')
			}
		}
		if spec.in_pause != '' {
			println('- the pause was reached in ${pauses}/${rounds} rounds')
			if pauses < rounds {
				println('  - NOT MEASURED in ${rounds - pauses} rounds: the program never stopped at the pause, so nothing ran in the window')
				if build == 'head' {
					flagged = true
				}
			}
		}
		if printed.len > 0 {
			println('- what the copies printed in the first round:')
			for text in printed {
				println('  - `${text}`')
			}
		}
		if build == 'head' && (failing > 0 || differing > 0 || actor_failed > 0 || odd_lines.len > 0) {
			flagged = true
		}
	}
	os.rm(stop) or {}
	os.rm(at) or {}
	os.rm(go_on) or {}
	remove_tree(c.root)
	return if flagged { 1 } else { 0 }
}

fn signature(output string, pattern string) []string {
	mut re := regex.regex_opt(pattern) or {
		fail('bad fail_regex ${pattern}: ${err}')
		return []
	}
	mut seen := map[string]bool{}
	for found in re.find_all_str(output) {
		// Keep the function name alone, so a shifted line number is not a new failure.
		seen[found.all_after_last(' ')] = true
	}
	mut names := seen.keys()
	names.sort()
	return names
}

// fn_name returns the name in a `fn` header line, without a receiver.
fn fn_name(header string) string {
	mut rest := header.all_after('fn ').trim_space()
	if rest.starts_with('(') {
		rest = rest.all_after(') ')
	}
	mut end := 0
	for end < rest.len && (rest[end].is_alnum() || rest[end] == `_`) {
		end++
	}
	return rest[..end]
}

// code_view returns `line`, at the same length, with the inside of every quoted literal made of `_`
// and of every comment made of spaces, and whether a quote is left open. The quotes and `//`, `/*` and
// `*/` stay, and an interpolation is part of its string. A caller searches the view and cuts from
// `line`. V's own scanner reads the line, on its own: a line inside a string or a comment that starts
// on an earlier line is read as code.
fn code_view(line string) (string, bool) {
	mut view := line.bytes()
	mut files := token.FileSet.new()
	mut file := files.add_file('line.v', line.len)
	file.index_lines(line)
	mut s := scanner.new_scanner(&pref.Preferences{}, .scan_comments)
	s.init(file, line)
	mut quote := -1 // where the literal being read opens
	for {
		tok := s.scan()
		if tok == .eof {
			break
		}
		if tok == .comment {
			text := line[s.pos..s.offset]
			closed := text.len >= 4 && text.starts_with('/*') && text.ends_with('*/')
			for i in s.pos + 2 .. s.offset - if closed { 2 } else { 0 } {
				view[i] = ` `
			}
			continue
		}
		if quote < 0 && tok in [.string, .char] {
			// A raw or C string starts at its letter.
			quote = if line[s.pos] in [`'`, `\x22`, `\x60`] { s.pos } else { s.pos + 1 }
		}
		if quote >= 0 && !s.in_str_inter && !s.in_str_incomplete {
			closed := line[s.offset - 1] == line[quote]
			for i in quote + 1 .. s.offset - if closed { 1 } else { 0 } {
				view[i] = `_`
			}
			quote = -1
		}
	}
	// An interpolation that does not end on the line.
	if quote >= 0 {
		for i in quote + 1 .. line.len {
			view[i] = `_`
		}
	}
	open := quote >= 0 || s.diagnostics.any((it.message.starts_with('unterminated')
		|| it.message.starts_with('unfinished')) && !it.message.contains('comment'))
	return view.bytestr(), open
}

// clause_drops returns, for a line whose condition joins clauses with `&&` or `||`, the texts
// whose removal drops one clause each, those of a group in parentheses or brackets included.
fn clause_drops(line string) []string {
	mut drops, start, end := top_clause_drops(line)
	drops << group_drops(line, start, end)
	return drops
}

// top_clause_drops returns the drops of the clauses outside every group, and where the condition
// starts and ends on the line.
fn top_clause_drops(line string) ([]string, int, int) {
	code := line.trim_space()
	start := line.len - line.trim_left(' \t').len
	lead := code.starts_with('&& ') || code.starts_with('|| ')
	mut s := start
	if !lead {
		for word in ['} else if ', '} \$else \$if ', 'return ', 'if ', '\$if ', 'for ', 'assert '] {
			if code.starts_with(word) {
				s = start + word.len
				break
			}
		}
		if s == start {
			if at := line.index(':= ') {
				s = at + 3
			} else if at := line.index(' = ') {
				s = at + 3
			}
		}
		// `x := if a { b } else { c }`, `return $if a { b } $else { c }`: the condition is the
		// inline if's, and a drop keeps its keyword and its branches.
		for word in ['if ', '\$if '] {
			if line[s..].starts_with(word) {
				s += word.len
				break
			}
		}
	}
	mut e := line.len
	if code.ends_with(' {') {
		e = line.trim_right(' \t').len - 2
	} else if line[..s].ends_with('if ') {
		// `x := if a && b { c } else { d }`: the condition ends at the block.
		e = block_start(line, s)
	}
	mut ops := []int{}
	mut depth := 0
	view, _ := code_view(line)
	for i := s; i < e; i++ {
		ch := view[i]
		if ch in [`(`, `[`] {
			depth++
		} else if ch in [`)`, `]`] {
			depth--
		} else if depth == 0 && i + 4 <= e && view[i..i + 4] in [' && ', ' || '] && i > s {
			ops << i
		}
	}
	mut drops := []string{}
	if lead {
		first_end := if ops.len > 0 { ops[0] + 1 } else { e }
		drops << line[s..first_end]
	} else if ops.len > 0 {
		drops << line[s..ops[0] + 4]
	}
	for k, at in ops {
		end := if k + 1 < ops.len { ops[k + 1] } else { e }
		drops << line[at..end]
	}
	return drops, s, e
}

// block_start returns where the first ` {` at or after `from` that opens the block of a condition
// stands, outside strings and brackets, or the line's length. The braces of `unsafe` and `or` are
// part of the condition.
fn block_start(line string, from int) int {
	mut depth := 0
	mut braces := 0
	view, _ := code_view(line)
	for i := from; i < line.len; i++ {
		ch := view[i]
		if ch in [`(`, `[`] {
			depth++
		} else if ch in [`)`, `]`] {
			depth--
		} else if ch == `{` {
			word := view[from..i].fields()
			last := if word.len > 0 { word.last().trim_left('!(') } else { '' }
			if braces > 0 || last in ['unsafe', 'or'] {
				braces++
			} else if depth == 0 && view[i - 1] == ` ` {
				return i - 1
			}
		} else if ch == `}` && braces > 0 {
			braces--
		}
	}
	return line.len
}

// Group is an open bracket of a line: the bracket, where each of its comma-separated parts starts,
// and the `&&` and `||` of its own level.
struct Group {
	open u8
mut:
	starts []int
	ops    []int
	end    int
}

// group_drops returns the clause drops inside every group that `line[from..to]` opens and closes, an
// outer group's before those of a group in it. A comma ends a clause, and the text in braces (the
// body of a function literal, an `or` block, a struct literal) is left whole, except for the groups
// in it.
fn group_drops(line string, from int, to int) []string {
	mut drops := []string{}
	view, _ := code_view(line)
	mut opened := []Group{}
	mut groups := []Group{}
	for i := from; i < to; i++ {
		ch := view[i]
		if ch in [`(`, `[`, `{`] {
			opened << Group{
				open:   ch
				starts: [i + 1]
			}
		} else if ch in [`)`, `]`, `}`] && opened.len > 0 {
			mut group := opened.pop()
			group.end = i
			if group.open != `{` {
				groups << group
			}
		} else if opened.len > 0 {
			top := opened.len - 1
			if ch == `,` {
				opened[top].starts << i + 1
			} else if ch == `|` && view[opened[top].starts.last()..i].trim_space() == '' {
				// The parameters of a lambda, `|a, b|`, come before its condition.
				i = view.index_after('|', i + 1) or { to }
				opened[top].starts[opened[top].starts.len - 1] = i + 1
			} else if view[i..].starts_with(' && ') || view[i..].starts_with(' || ') {
				opened[top].ops << i
			}
		}
	}
	groups.sort(a.starts[0] < b.starts[0])
	for group in groups {
		for k, start in group.starts {
			end := if k + 1 < group.starts.len { group.starts[k + 1] - 1 } else { group.end }
			drops << part_drops(line, start, end, group.ops)
		}
	}
	return drops
}

// part_drops returns the clause drops of `line[from..to]`, one part of a group, at those of `ops`
// that stand in its condition: not in the label of a named argument, nor after the condition of an
// `if` or `match`.
fn part_drops(line string, from int, to int, ops []int) []string {
	mut start := from
	mut end := to
	for line[start] == ` ` {
		start++
	}
	mut word := line[start..to].all_before(' ')
	if word.ends_with(':') && start + word.len < to
		&& word.trim_right(':').bytes().all(it.is_alnum() || it == `_`) {
		start += word.len + 1
		word = line[start..to].all_before(' ')
	}
	if word in ['if', 'match'] {
		start += word.len + 1
		block := block_start(line, start)
		if block < to {
			end = block
		}
	}
	at := ops.filter(it >= start && it < end)
	if at.len == 0 {
		return []
	}
	mut drops := [line[start..at[0] + 4]]
	for k, op in at {
		drops << line[op..if k + 1 < at.len { at[k + 1] } else { end }]
	}
	return drops
}

// top_level_comparison reports whether `expr` is one value that holds a comparison outside every
// bracket and string. Several values (`a == b, c`) are not one answer to replace.
fn top_level_comparison(expr string) bool {
	mut depth := 0
	mut found := false
	view, _ := code_view(expr)
	for i := 0; i < view.len; i++ {
		ch := view[i]
		if ch in [`(`, `[`] {
			depth++
		} else if ch in [`)`, `]`] {
			depth--
		} else if depth == 0 && ch == `,` {
			return false
		} else if depth == 0 && [' == ', ' != ', ' !in ', ' in ', ' < ', ' > ', ' <= ', ' >= ',
			' is ', ' !is '].any(view[i..].starts_with(it)) {
			found = true
		}
	}
	return found
}

// lone_comparison returns the expression of `x := a == b` or `return a != b`: one comparison that
// is stored or returned as it is. Conditions joined with `&&`/`||` get clause mutants instead.
fn lone_comparison(line string) ?string {
	code := line.trim_space()
	if code.starts_with('//') || code.contains('{') {
		return none
	}
	mut expr := ''
	if code.starts_with('return ') {
		expr = code['return '.len..]
	} else if at := code.index(' := ') {
		left := code[..at]
		if left.contains('(') || left.contains(',') {
			return none
		}
		expr = code[at + 4..]
	} else {
		return none
	}
	if expr.contains(' && ') || expr.contains(' || ') || !top_level_comparison(expr) {
		return none
	}
	return expr
}

// string_wrappers lists the plain functions of a V file that take one string and return a string:
// the ones that put a path or a name into one spelling before it is stored or compared.
fn string_wrappers(lines []string) []string {
	mut out := []string{}
	for raw in lines {
		line := raw.trim_right('\r')
		if !line.starts_with('fn ') && !line.starts_with('pub fn ') {
			continue
		}
		rest := line.all_after('fn ')
		if rest.starts_with('(') {
			continue
		}
		name := fn_name(line)
		params := rest.all_after(name + '(').all_before(')')
		ret := rest.all_after(')').trim_space().trim_right('{').trim_space()
		if ret == 'string' && !params.contains(',') && params.trim_space().ends_with(' string') {
			out << name
		}
	}
	return out
}

// fn_bodies returns the text of every top-level function of a V file, by name. Methods of one name
// on several types share an entry.
fn fn_bodies(path string) map[string]string {
	text := os.read_file(path) or {
		fail('cannot read ${path}: ${err}')
		return {}
	}
	lines := text.replace('\r', '').split('\n')
	mut out := map[string]string{}
	for f in parse_fns(lines) {
		out[f.name] += lines[f.start..f.end + 1].join('\n') + '\n'
	}
	return out
}

// changed_functions names the functions of `path` whose text differs from `base_path`, the same
// file at an earlier revision, or that are not in it.
fn changed_functions(base_path string, path string) []string {
	old := fn_bodies(base_path)
	mut out := []string{}
	for name, body in fn_bodies(path) {
		if name !in old || old[name] != body {
			out << name
		}
	}
	return out
}

// changed_constant_mutants lists two mutants, the value halved and doubled, for every top-level
// integer constant of `path` whose line is not in `base_path`, the same file at an earlier
// revision: `const n = 3600`, `pub const n = 3600`, or `n = 3600` inside a `const (` block, with
// a `//` comment after the value allowed. The value is an integer literal (`1_000`, `0x105`), an
// expression of such literals with `*`, `<<`, `+` and `-` (`1 << 20`), or either inside a cast to
// an integer type (`u64(1024 * 1024)`, rev 163); the mutant keeps the cast. A value that halving
// or doubling leaves unchanged (0) gives no mutant, nor does a doubled value the cast's type
// cannot hold; any other value (a name, a call, a float, a string) gives none, and
// `changed_constants_skipped` names it. A test set that tries only a threshold's far extremes
// passes one of the two (graphify gc-large-blocks, adversarial round 4, 2026-11-28: no test kept
// a temp between 1 s and 2 h old, so `stale_temp_age = 3600` could be anything from 1 to 7199).
fn changed_constant_mutants(base_path string, path string) []Mutant {
	mut out := []Mutant{}
	for d in changed_constants(base_path, path) {
		value, cast := const_int_value(d.raw) or { continue }
		for new_value, what in {
			value / 2: 'halved'
			value * 2: 'doubled'
		} {
			if new_value == value || new_value < 0 || new_value > int_type_max(cast) {
				continue
			}
			out << Mutant{
				file:    path
				line:    d.line
				find:    '= ${d.raw}'
				replace: if cast == '' { '= ${new_value}' } else { '= ${cast}(${new_value})' }
				note:    'const ${d.name}: the value ${what}'
			}
		}
	}
	return out
}

// changed_constants_skipped names, in file order, every constant that `changed_constant_mutants`
// reads as changed and plants no bug for: a value it cannot evaluate to an integer, or 0. The
// summary line prints them, so a pass fills their rows by hand instead of reading "none" (rev 163:
// `u64(1024 * 1024)` on vlang/v PR 28164 got no bug while the line said no constant changed).
fn changed_constants_skipped(base_path string, path string) []string {
	mut out := []string{}
	for d in changed_constants(base_path, path) {
		value, _ := const_int_value(d.raw) or {
			out << d.name
			continue
		}
		if value == 0 {
			out << d.name
		}
	}
	return out
}

struct ConstDecl {
	line int
	name string
	raw  string
}

// changed_constants lists the top-level constants of `path` whose line is not in `base_path`:
// `const n = v`, `pub const n = v`, or `n = v` inside an unindented `const (` block. `raw` is the
// value as written, without a trailing `//` comment.
fn changed_constants(base_path string, path string) []ConstDecl {
	base_text := os.read_file(base_path) or {
		fail('cannot read ${base_path}: ${err}')
		return []
	}
	text := os.read_file(path) or {
		fail('cannot read ${path}: ${err}')
		return []
	}
	mut old := map[string]bool{}
	for line in base_text.replace('\r', '').split('\n') {
		old[line.trim_space()] = true
	}
	mut out := []ConstDecl{}
	mut in_block := false
	for i, line in text.replace('\r', '').split('\n') {
		code := line.trim_space()
		mut decl := ''
		if in_block {
			if code == ')' {
				in_block = false
				continue
			}
			decl = code
		} else if code in ['const (', 'pub const ('] && line == code {
			in_block = true
			continue
		} else if line.starts_with('const ') {
			decl = line.all_after('const ')
		} else if line.starts_with('pub const ') {
			decl = line.all_after('pub const ')
		}
		if code in old || !decl.contains(' = ') {
			continue
		}
		out << ConstDecl{
			line: i + 1
			name: decl.all_before(' = ').trim_space()
			raw:  without_comment(decl.all_after(' = ')).trim_space()
		}
	}
	return out
}

// The integer types of V's documentation (doc/docs.md, "Primitive types").
const int_type_names = ['i8', 'i16', 'i32', 'i64', 'i128', 'u8', 'u16', 'u32', 'u64', 'u128', 'int',
	'uint']

// int_type_max is the largest value of the integer type `name` that a planted bug may take,
// capped at the i64 maximum vprobe computes in; '' (no cast) and the wide types get that cap.
fn int_type_max(name string) i64 {
	return match name {
		'i8' { 127 }
		'u8' { 255 }
		'i16' { 32767 }
		'u16' { 65535 }
		'i32' { 2147483647 }
		'u32' { 4294967295 }
		else { max_i64 }
	}
}

// const_int_value evaluates `raw`, a constant's value as written, to a non-negative integer, and
// gives the integer type it is cast to ('' when there is none). It returns none for anything
// else: a name, a call that is not an integer cast, a float, a string, a leading sign, a value
// past the i64 maximum, or a negative result.
fn const_int_value(raw string) ?(i64, string) {
	mut cast := ''
	mut expr := raw
	if raw.ends_with(')') && raw.contains('(') {
		cast = raw.all_before('(')
		if cast !in int_type_names {
			return none
		}
		expr = raw.all_after('(')#[..-1]
	}
	// Tokens: literals and the four operators; any other character ends the reading.
	mut toks := []string{}
	mut i := 0
	for i < expr.len {
		c := expr[i]
		if c == ` ` {
			i++
		} else if c in [`*`, `+`, `-`] {
			toks << c.ascii_str()
			i++
		} else if c == `<` && i + 1 < expr.len && expr[i + 1] == `<` {
			toks << '<<'
			i += 2
		} else if c.is_digit() {
			start := i
			for i < expr.len && (expr[i].is_alnum() || expr[i] == `_`) {
				i++
			}
			toks << expr[start..i]
		} else {
			return none
		}
	}
	// Literals stand at the even places and operators at the odd ones. `*` and `<<` bind tighter
	// than `+` and `-`, as in V.
	if toks.len % 2 == 0 {
		return none
	}
	mut sum := i64(0)
	mut sign := u8(`+`)
	mut term := i64(0)
	for k := 0; k < toks.len; k += 2 {
		// An operator where a literal belongs does not parse.
		v := strconv.parse_int(toks[k], 0, 64) or { return none }
		// parse_int gives the maximum, not an error, for a literal past it.
		if v == max_i64 {
			return none
		}
		op := if k == 0 { '+' } else { toks[k - 1] }
		match op {
			'*' {
				if term != 0 && v > max_i64 / term {
					return none
				}
				term *= v
			}
			'<<' {
				if v >= 63 || term > max_i64 >> v {
					return none
				}
				term <<= v
			}
			'+', '-' {
				// At k == 0 this adds the 0 the term starts at.
				sum = add_signed(sum, sign, term)?
				sign = op[0]
				term = v
			}
			else {
				return none
			}
		}
	}
	sum = add_signed(sum, sign, term)?
	if sum < 0 {
		return none
	}
	return sum, cast
}

// add_signed adds `term` to `sum`, or subtracts it when `sign` is `-`, and returns none when the
// sum would pass the i64 maximum.
fn add_signed(sum i64, sign u8, term i64) ?i64 {
	if sign == `-` {
		return sum - term
	}
	if sum > max_i64 - term {
		return none
	}
	return sum + term
}

// loop_iterable returns what a `for x in items {` loop goes over, so a mutant can cut it to its
// first or last item: a loop that should look at every item and looks at one passes any test whose
// interesting item comes first (vlang/v PR 31407, adversarial round 15, 2026-11-14). Number ranges
// (`0 .. n`) are left out.
fn loop_iterable(line string) ?string {
	code := line.trim_space()
	if !code.starts_with('for ') || !code.ends_with(' {') || code.contains(' .. ') {
		return none
	}
	at := code.index(' in ') or { return none }
	if at + 4 > code.len - 2 {
		// `for k, v in {`: the loop goes over a literal that starts on this line, nothing to cut.
		return none
	}
	iterable := code[at + 4..code.len - 2].trim_space()
	if iterable == '' || line.count(' in ${iterable} {') != 1 {
		return none
	}
	return iterable
}

// loop_stop_line returns the 0-based line of the `}` that closes the `for` loop on line `at`, when
// the loop skips items with a `continue` of its own: a mutant that ends the loop there acts on the
// first item that gets past the skips and leaves the rest alone. A test whose acting items all sit
// in one item of the loop passes it (vlang/v PR 33063, adversarial round 3, 2026-11-30: the
// preincludes were moved out of the first tagged directive group only). A loop with no skip is
// left out: there the mutant is the first-item cut again.
fn loop_stop_line(lines []string, at int) ?int {
	line := lines[at].trim_right('\r')
	indent := line[..line.len - line.trim_left('\t').len]
	mut skips := false
	for j in at + 1 .. lines.len {
		code := lines[j].trim_right('\r')
		if code == indent + '}' {
			return if skips { j } else { none }
		}
		if code == indent + '\t\tcontinue' {
			skips = true
		}
	}
	return none
}

// field_write returns the statement on `line` when all it does is store a value in a field
// (`a.b = x`, `a.b[k] = x`). Dropping it is a mutant no condition-based kind lists: a field another
// function reads later, such as a flag or a timestamp, can be left unset and every test still pass
// (vlang branch claude/quic-anti-deadlock-pto, adversarial round 1, 2026-11-22: the
// `ld.timer_set_at = now` of an ACK and the `c.handshake_ack_received = true` it depends on).
// A value that goes on to a further line (`a.b = Foo{`) is left alone: dropping one line of it
// would not compile.
fn field_write(line string) ?string {
	code := line.trim_space()
	if code.starts_with('//') {
		return none
	}
	at := code.index(' = ') or { return none }
	lhs := code[..at]
	// Never empty: `code` is trimmed, so something follows the ` = `.
	rhs := code[at + 3..].trim_space()
	if !lhs.contains('.') || rhs[rhs.len - 1] in [`{`, `(`, `[`, `,`] {
		return none
	}
	for ch in lhs {
		if !(ch.is_letter() || ch.is_digit() || ch in [`_`, `.`, `[`, `]`]) {
			return none
		}
	}
	return code
}

// literal_field returns the field on `line` when the line is one whole field of a literal written one
// field per line (`copy: copy_of(s.file, roots)`). Dropping it leaves the field at its default, a
// mutant no other kind lists: a value that a new caller reads from a table the change fills can be
// left out with every test still passing (graphify gc-giant-blocks, adversarial round 1, 2026-12-01:
// the `copy:` of each C declaration, which keeps a call in its own copy of V, rev 154). A label
// (`outer: for`), a value that goes on to a further line, and a key that is no name are left alone.
// A one-line literal (`Foo{a: x}`) is not covered.
fn literal_field(line string) ?string {
	code := line.trim_space()
	at := code.index(': ') or { return none }
	// A comment is no field: its key starts with `/`, which the check below refuses.
	key := code[..at]
	// Never empty: `code` is trimmed, so something follows the `: `.
	value := code[at + 2..].trim_space()
	// (a label, `outer: for x in xs {`, opens a bracket it does not close, below)
	if key == '' || !(key[0].is_letter() || key[0] == `_`) {
		return none
	}
	for ch in key {
		if !(ch.is_letter() || ch.is_digit() || ch == `_`) {
			return none
		}
	}
	if !closes_on_line(value) || value[value.len - 1] == `,` {
		return none
	}
	return code
}

// release_statement returns the statement on `line` when all it does is give a resource back: close
// a handle, free memory, release a lock, at once or in a `defer` written on that line (then the
// whole `defer` is returned), its error ignored with `or {}`, passed on with `!`, or neither.
// Dropping it is a mutant no condition-based kind lists, and a test that only compares results
// passes without it (vlang branch os-walk-windows-reuse-find-attrs, adversarial round 1,
// 2026-11-20: a walk without its `C.FindClose` passed every test).
fn release_statement(line string) ?string {
	code := line.trim_space()
	if code.starts_with('//') {
		return none
	}
	// The same statement inside a one-line `defer { ... }`, `unsafe { ... }`, or the second in the
	// first (issue 95). A block that opens or closes on another line is not unwrapped.
	mut inner := code
	for open in ['defer { ', 'unsafe { '] {
		if inner.starts_with(open) && inner[open.len..].ends_with(' }') {
			inner = inner[open.len..inner.len - 2]
		}
	}
	// A call that is the whole statement: its opening parenthesis closes at the end of the line.
	for start in ['C.FindClose(', 'C.CloseHandle(', 'C.fclose(', 'C.close(', 'C.closedir(', 'C.free(',
		'C.LocalFree(', 'free('] {
		if inner.starts_with(start) && matching_paren(inner, start.len - 1) == inner.len - 1 {
			return code
		}
	}
	// A method call on one name or field, with nothing before it and at most a `!` or an empty
	// `or {}` after it (issue 99). An `or` block that does something is not taken: its code would
	// go too.
	call := inner.trim_string_right(' or {}').trim_string_right('!')
	for end in ['.close()', '.free()', '.unlock()', '.runlock()'] {
		if call.ends_with(end) && !call.contains(' ') {
			return code
		}
	}
	return none
}

// respelling_methods are the methods of `string` (vlib/builtin/string.v) that give the same text in
// another spelling: another case, or without characters at its ends. A method that cuts or
// rewrites the text (`all_before`, `replace`) is not one.
const respelling_methods = ['to_lower', 'to_lower_ascii', 'to_upper', 'to_upper_ascii', 'trim_space',
	'trim_space_left', 'trim_space_right', 'trim', 'trim_left', 'trim_right', 'trim_string_left',
	'trim_string_right']

// RespellingDrop is one call that respells a string, and the edit that leaves it out of its line.
struct RespellingDrop {
	find    string // occurs once on the line
	replace string
	call    string
}

// respelling_drops lists the calls on `line` that only respell a string (`s.to_lower()`), each with
// the edit that leaves the value as it came. No condition-based kind lists them: a test whose one
// unusual spelling gives the same answer with and without the call passes either way (vlang/v
// branch asm-intel-ptr-shift-width, adversarial round 1, 2026-12-15: `DWORD` read as no 64-bit
// size, which is also the answer for `dword`). Text in quotes and comments is left alone, so a call
// inside an interpolation is not listed, and neither is a call that closes on another line.
fn respelling_drops(line string) []RespellingDrop {
	mut out := []RespellingDrop{}
	view, _ := code_view(line)
	for i := 0; i < view.len; i++ {
		if view[i] != `.` {
			continue
		}
		mut open := i + 1
		for open < line.len && is_ident_char(line[open]) {
			open++
		}
		if open == line.len || line[open] != `(` || line[i + 1..open] !in respelling_methods {
			continue
		}
		close := matching_paren(line, open)
		if close < 0 {
			continue
		}
		call := line[i..close + 1]
		if is_array_trim(line, i, call) {
			continue
		}
		if line.count(call) == 1 {
			out << RespellingDrop{call, '', call}
		} else {
			// The line up to the end of the call occurs once.
			out << RespellingDrop{line[..close + 1], line[..i], call}
		}
	}
	return out
}

// is_array_trim tells whether the `call` at `at` is `items.trim(n)` as a whole statement, which
// shortens an array in place: what is left without it does nothing. A string's `trim` is a whole
// statement only as the value of a block; it is told apart by a quoted argument, so `s.trim(cut)`
// there is taken for the array's.
fn is_array_trim(line string, at int, call string) bool {
	if !call.starts_with('.trim(') || call[6] in [`'`, `"`, `\``] {
		return false
	}
	return at + call.len == line.len
		&& line[..at].trim_space().bytes().all(is_ident_char(it) || it == `.`)
}

// file_enum_members maps each member of an enum declared in the file (`enum E {` or
// `pub enum E {`, one member per line) to all the members of its enum, in order. A member that
// two enums of the file share is left out: which enum a comparison with it means cannot be read
// from the text, and a planted member of the other enum would not compile.
fn file_enum_members(lines []string) map[string][]string {
	mut enums := [][]string{}
	mut cur := []string{}
	mut in_enum := false
	for raw in lines {
		code := raw.trim_space()
		if !in_enum {
			if (code.starts_with('enum ') || code.starts_with('pub enum ')) && code.ends_with(' {') {
				in_enum = true
				cur = []string{}
			}
			continue
		}
		if code.starts_with('}') {
			enums << cur
			in_enum = false
			continue
		}
		// A blank line, a comment or an attribute starts with no name character and adds nothing.
		mut n := 0
		for n < code.len && (code[n].is_alnum() || code[n] == `_`) {
			n++
		}
		if n > 0 {
			cur << code[..n]
		}
	}
	mut count := map[string]int{}
	for e in enums {
		for m in e {
			count[m]++
		}
	}
	mut out := map[string][]string{}
	for e in enums {
		for m in e {
			if count[m] == 1 {
				out[m] = e
			}
		}
	}
	return out
}

// state_check_mutants lists, for each `x == .m` and `x != .m` on `line` where `.m` is a member of
// an enum in `states` with three or more members, one mutant per other member `.o`: `x != .o` for
// `==` (the check also holds in every state but `.o`) and `x == .o` for `!=`. A check tested in
// two of three states passes with the third added. Missed on vlang/v PR 28164's h3 client fixes
// (adversarial round of 2026-12-06): `r.mode == .frame_header` passed every test as
// `r.mode != .data_payload`. A comment line, text after a `//` comment, and a comparison whose text
// occurs twice on the line give none.
fn state_check_mutants(path string, line_no int, line string, current string, states map[string][]string) []Mutant {
	code := without_comment(line)
	mut out := []Mutant{}
	for op in [' == .', ' != .'] {
		mut from := 0
		for from < code.len {
			rel := code[from..].index(op) or { break }
			at := from + rel
			from = at + op.len
			mut m_end := from
			for m_end < code.len && (code[m_end].is_alnum() || code[m_end] == `_`) {
				m_end++
			}
			member := code[from..m_end]
			mut l_start := at
			for l_start > 0 && (code[l_start - 1].is_alnum() || code[l_start - 1] in [
				`_`,
				`.`,
			]) {
				l_start--
			}
			left := code[l_start..at]
			// A name no enum of the file holds reads as an empty list.
			if left == '' || states[member].len < 3 {
				continue
			}
			find := code[l_start..m_end]
			if line.count(find) != 1 {
				continue
			}
			flipped := if op == ' == .' { '!=' } else { '==' }
			for o in states[member] {
				if o == member {
					continue
				}
				out << Mutant{
					file:    path
					line:    line_no
					find:    find
					replace: '${left} ${flipped} .${o}'
					note:    if flipped == '!=' {
						'${current}: state check also holds in every state but .${o}'
					} else {
						'${current}: state check holds only in .${o}'
					}
				}
			}
		}
	}
	return out
}

// closes_on_line says whether `code` closes as many brackets as it opens and leaves no quote open.
// It counts them, so the kinds and the order are not compared. Text in quotes and comments does not
// count.
fn closes_on_line(code string) bool {
	view, open := code_view(code)
	if open {
		return false
	}
	mut depth := 0
	for ch in view {
		match ch {
			`(`, `[`, `{` { depth++ }
			`)`, `]`, `}` { depth-- }
			else {}
		}
	}
	return depth == 0
}

// without_comment returns `code` up to a `//` comment at its end; a `//` in quotes or in a `/* */`
// comment is text.
fn without_comment(code string) string {
	view, _ := code_view(code)
	at := view.last_index('//') or { return code }
	// A `//` right after a `*` is where one block comment ends and the next starts.
	if at > 0 && view[at - 1] == `*` {
		return code
	}
	return code[..at].trim_space()
}

// append_statement returns the statement on `line` when all it does is add to a list (`a.b << x`).
// A test that only reads what the function gives back passes without it: the line is dead, or
// what it adds has no test (vlang/v branch claude/quic-tls-server-handshake, adversarial round 1,
// 2026-12-18: the client's Finished was added to a transcript that nothing reads afterwards, rev
// 205). Left alone: a shift whose answer is used on its own line, a value that goes on to a further
// line, an append inside a block on one line (`.a { out << x }`), one whose left side holds more
// than names, `.`, `[` and `]` (`m['k'] << x`), and one before a `/* */` comment. A shift that is a
// block's whole value, alone on its line, reads as an append and is planted, and so does one line of
// a longer expression: cmd_mutate lists a drop that does not compile as not applicable.
fn append_statement(line string) ?string {
	code := without_comment(line.trim_space())
	at := code.index(' << ') or { return none }
	// A list is a name: `1 << n` is a shift.
	if !(code[0].is_letter() || code[0] == `_`) {
		return none
	}
	if !code[..at].bytes().all(is_ident_char(it) || it in [`.`, `[`, `]`]) {
		return none
	}
	if code[code.len - 1] in [`,`, `+`, `-`, `*`, `/`, `|`, `&`] || !closes_on_line(code) {
		return none
	}
	return line.trim_space()
}

// runs_something says whether `value`, what a dropped append added, may do something besides giving
// a value: a call, a propagation (`!`, `?`), an `or` block or a channel receive. It then still runs,
// as `_ = value`: without a read that moves a reader on, the loop around it may never end, and a
// test that catches a lost skip says nothing about the append. The signs are looked for anywhere, in
// quotes too, where `_ =` changes nothing.
fn runs_something(value string) bool {
	return value.contains_any('(!?') || value.contains(' or {') || value.contains('<-')
}

// neighbour_operators names, for each comparison, the operators beside it: the equal case moved in or
// out, or one side of the number added or dropped.
const neighbour_operators = {
	'==': ['<=', '>=']
	'!=': ['<', '>']
	'<':  ['<=']
	'<=': ['<']
	'>':  ['>=']
	'>=': ['>']
}

// NeighbourEdit is one planted edit of a line: `find`, which occurs once on it, becomes `replace`.
struct NeighbourEdit {
	find    string
	replace string
	what    string
}

// neighbour_edits lists the edits of `line` that move a limit by one step: each comparison with an
// integer literal or a `.len` with the operators beside its own, and each `x.len - N` inside
// brackets with N one less and one more. A test that sends one wrong length, or one wrong end, passes
// with these planted (vlang/v branch claude/quic-tls-server-handshake, adversarial round 2,
// 2026-12-19, rev 185). And each look for a value in a list (`x in list`) as a look at its first
// entry (`x in list#[..1]`), which passes when every test lists the wanted value first or alone
// (the same branch, round 1, 2026-12-18, rev 205). Left alone: the first line of a `for` header,
// which can then run without end; a `.len` or a mask (`x & 0x80`) against 0, where the edit changes
// nothing or gives one fixed answer, which other kinds plant (a mask with the sign bit aside); a
// negative number (`n != -1`); a list that is no plain name (`x in [1, 2]`, `x in f(y)`); a range
// (`x in lo .. hi`); comments and quoted text; and operators without a space on both sides, which
// vfmt does not write.
fn neighbour_edits(line string) []NeighbourEdit {
	code := line.trim_space()
	if code.starts_with('for ') || code.starts_with('$for ') || code.contains(': for ') {
		return []
	}
	mut out := []NeighbourEdit{}
	view, _ := code_view(line)
	mut depth := 0
	mut word := 0 // where the text since the last space or tab outside quotes and comments starts
	for i := 0; i < view.len; i++ {
		match view[i] {
			`[` {
				depth++
			}
			`]` {
				depth--
			}
			`\t` {
				word = i + 1
			}
			` ` {
				left := line[word..i]
				op := view[i + 1..].all_before(' ')
				start := i + op.len + 2
				word_start := word
				word = i + 1
				if start >= line.len {
					continue
				}
				mut end := start
				for end < line.len && (is_ident_char(line[end]) || line[end] == `.`) {
					end++
				}
				right := line[start..end]
				if op == '-' && depth > 0 && left.ends_with('.len') && is_decimal(right) {
					n := right.int()
					for other in [n - 1, n + 1] {
						if other >= 0 {
							out << neighbour_edit(line, word_start, end, '${left} - ${other}',
								'the bound is one off')
						}
					}
				}
				bare := left.trim_left('(!')
				if op in ['in', '!in'] && is_list_name(right)
					&& (end >= line.len || line[end] in [` `, `)`, `,`, `]`, `}`])
					&& !line[end..].starts_with(' ..') {
					// The list is cut, not the left side, which can be longer than this word
					// (`a + b in xs`), and no entry is compared with `==`, which a sum type or an
					// option refuses.
					edit := neighbour_edit(line, start - op.len - 1, end, '${op} ${right}#[..1]',
						'the look is at the first entry only')
					out << edit
				}
				left_len := left.ends_with('.len')
				right_len := right.ends_with('.len')
				before := line[..word_start]
				if right == '0' && before.ends_with(' & ') {
					continue
				}
				if (left_len && right == '0') || (right_len && bare == '0') {
					continue
				}
				if left_len || right_len || is_integer(bare) || is_integer(right) {
					for other in neighbour_operators[op] {
						out << neighbour_edit(line, word_start, end, '${left} ${other} ${right}',
							'the comparison is its neighbour')
					}
				}
			}
			else {}
		}
	}
	return out
}

// neighbour_edit replaces `line[from..to]` by `text`. When that part occurs twice on the line, the
// edit takes the line up to `to`, which occurs once.
fn neighbour_edit(line string, from int, to int, text string, what string) NeighbourEdit {
	if line.count(line[from..to]) < 2 {
		return NeighbourEdit{
			find:    line[from..to]
			replace: text
			what:    what
		}
	}
	return NeighbourEdit{
		find:    line[..to]
		replace: line[..from] + text
		what:    what
	}
}

// is_list_name says whether `s`, which holds letters, digits, `_` and dots, is a name, with the names
// it is a field of (`h.list`), and no number or range.
fn is_list_name(s string) bool {
	return s.split('.').all(it != '' && !it[0].is_digit())
}

// is_integer says whether `s` is an integer literal: a digit, then digits, letters and `_`.
fn is_integer(s string) bool {
	return s != '' && s[0].is_digit() && s.bytes().all(is_ident_char(it))
}

// is_decimal says whether `s` holds decimal digits only, and at least one.
fn is_decimal(s string) bool {
	return s != '' && s.bytes().all(it.is_digit())
}

// generate_mutants lists, for the named functions of `path`, one mutant per clause of every
// condition and one per guard that returns early, so a predicate's checks are covered in full;
// one per `if` guard, whatever its body, forced to always fire (not a smart cast or binding);
// both constant answers for every lone comparison that is stored or returned; for every call
// of a local function that respells a string, the argument as it came; one per statement that
// only releases a resource, with that statement dropped; one per statement that only stores
// a value in a field, with that statement dropped; and one per field line of a literal written one
// field per line, dropped so the field takes its default (rev 154); and for a comparison with a
// member of an enum of the file that has three or more members, one per other member, so the
// check is tried in each state (rev 163); and one per call that only respells a string
// (`s.to_lower()`), with the string left as it came (rev 177); and each comparison with a number or
// a length as its neighbours, and each `x.len - N` in brackets with N one off (rev 185); and one
// per statement that only adds to a list, dropped (see `runs_something`), and one per look
// for a value in a list, as a look at its first entry (rev 205).
fn generate_mutants(path string, names []string) []Mutant {
	text := os.read_file(path) or {
		fail('cannot read ${path}: ${err}')
		return []
	}
	lines := text.split('\n')
	wrappers := string_wrappers(lines)
	states := file_enum_members(lines)
	mut out := []Mutant{}
	mut current := ''
	mut seen := map[string]bool{}
	for i, raw in lines {
		line := raw.trim_right('\r')
		if line.starts_with('fn ') || line.starts_with('pub fn ') {
			current = fn_name(line)
			seen[current] = true
			continue
		}
		if line == '}' {
			current = ''
			continue
		}
		if current !in names {
			continue
		}
		// A guard whose clauses all stand in a group still needs the mutants of a whole guard.
		drops, _, _ := top_clause_drops(line)
		for find in clause_drops(line) {
			out << Mutant{
				file:    path
				line:    i + 1
				find:    find
				replace: ''
				note:    '${current}: clause dropped'
			}
		}
		out << state_check_mutants(path, i + 1, line, current, states)
		code := line.trim_space()
		// Forcing a guard on finds a test that never sends the case the guard
		// keeps out, whatever its body does (rev 125).
		if code.starts_with('if ') && code.ends_with(' {') && !code.contains(':=')
			&& !code.contains(' is ') && code != 'if true {' {
			out << Mutant{
				file:    path
				line:    i + 1
				find:    code
				replace: 'if true {'
				note:    '${current}: guard always fires'
			}
		}
		if drops.len == 0 && code.starts_with('if ') && code.ends_with(' {') && !code.contains(':=')
			&& i + 1 < lines.len {
			// A comment may stand between the guard and what it does.
			mut k := i + 1
			for k < lines.len - 1 && lines[k].trim_space().starts_with('//') {
				k++
			}
			next := lines[k].trim_space()
			if next.starts_with('return') || next in ['continue', 'break'] {
				out << Mutant{
					file:    path
					line:    i + 1
					find:    code
					replace: 'if false {'
					note:    '${current}: guard never fires'
				}
			}
		}
		if code.starts_with('//') {
			continue
		}
		if release := release_statement(line) {
			if line.count(release) == 1 {
				out << Mutant{
					file:    path
					line:    i + 1
					find:    release
					replace: ''
					note:    '${current}: the release is dropped'
				}
			}
		}
		if write := field_write(line) {
			if line.count(write) == 1 {
				out << Mutant{
					file:    path
					line:    i + 1
					find:    write
					replace: ''
					note:    '${current}: the field write is dropped'
				}
			}
		}
		// The field is the whole trimmed line, so it occurs on the line once.
		if field := literal_field(line) {
			out << Mutant{
				file:    path
				line:    i + 1
				find:    field
				replace: ''
				note:    '${current}: the field is left out of the literal'
			}
		}
		for drop in respelling_drops(line) {
			out << Mutant{
				file:    path
				line:    i + 1
				find:    drop.find
				replace: drop.replace
				note:    '${current}: ${drop.call} is left out'
			}
		}
		if append := append_statement(line) {
			// The whole trimmed line, so it occurs on the line once.
			value := without_comment(append).all_after(' << ')
			out << Mutant{
				file:    path
				line:    i + 1
				find:    append
				replace: if runs_something(value) { '_ = ${value}' } else { '' }
				note:    '${current}: the append is dropped'
			}
		}
		for edit in neighbour_edits(line) {
			out << Mutant{
				file:    path
				line:    i + 1
				find:    edit.find
				replace: edit.replace
				note:    '${current}: ${edit.what}'
			}
		}
		if drops.len == 0 {
			if expr := lone_comparison(line) {
				for answer in ['true', 'false'] {
					out << Mutant{
						file:    path
						line:    i + 1
						find:    expr
						replace: answer
						note:    '${current}: the answer is always ${answer}'
					}
				}
			}
		}
		if iterable := loop_iterable(line) {
			// The reversed order catches a loop whose output order matters when every test gives
			// it one item, or items that are all alike (vlang/v PR 33063, adversarial round 3,
			// 2026-11-30: preincludes written in reverse passed both tests).
			for cut, what in {
				'#[..1]':     'the first item only'
				'#[-1..]':    'the last item only'
				'.reverse()': 'the items in reverse order'
			} {
				out << Mutant{
					file:    path
					line:    i + 1
					find:    ' in ${iterable} {'
					replace: ' in ${iterable}${cut} {'
					note:    '${current}: the loop sees ${what}'
				}
			}
			if stop := loop_stop_line(lines, i) {
				out << Mutant{
					file:    path
					line:    stop + 1
					find:    '}'
					replace: 'break }'
					note:    '${current}: the loop stops after the first item that gets past its skips'
				}
			}
		}
		for wrapper in wrappers {
			if wrapper == current {
				continue
			}
			for call in find_calls(line, wrapper) {
				out << Mutant{
					file:    path
					line:    i + 1
					find:    line[call.start..call.end]
					replace: call.arg1
					note:    '${current}: ${wrapper}() dropped'
				}
			}
		}
	}
	for name in names {
		if !seen[name] {
			fail('no function ${name} in ${path}')
		}
	}
	return out
}

struct MutantRun {
mut:
	row     string
	invalid string
	exit    int
	names   []string
	first   string
	crash   string
}

// crash_line returns the line that says the test program itself died (a panic, a fault), or ''.
// A crash ends the run before later tests print anything, so it is a kill whatever else failed.
fn crash_line(output string) string {
	for line in output.split_into_lines() {
		for mark in ['V panic:', 'Segmentation fault', 'signal 11', 'runtime error', 'core dumped'] {
			if line.contains(mark) {
				return digits_folded(line.trim_space())
			}
		}
	}
	return ''
}

// lcs_kept marks the lines of `b` that belong to a longest common subsequence of `a` and `b`:
// the lines `b` shares with `a` in the same order. The rest are the lines `b` added or changed.
fn lcs_kept(a []string, b []string) []bool {
	n := a.len
	m := b.len
	mut t := [][]int{len: n + 1, init: []int{len: m + 1}}
	for i := n - 1; i >= 0; i-- {
		for j := m - 1; j >= 0; j-- {
			t[i][j] = if a[i] == b[j] {
				t[i + 1][j + 1] + 1
			} else if t[i + 1][j] >= t[i][j + 1] {
				t[i + 1][j]
			} else {
				t[i][j + 1]
			}
		}
	}
	mut kept := []bool{len: m}
	mut i := 0
	mut j := 0
	for i < n && j < m {
		if a[i] == b[j] {
			kept[j] = true
			i++
			j++
		} else if t[i + 1][j] >= t[i][j + 1] {
			i++
		} else {
			j++
		}
	}
	return kept
}

// changed_lines gives the line numbers (from 1, as a mutant's `line`) of `path` that differ from
// `base_path`, the same file at an earlier revision. A function is matched to the base's function
// with the same header line; its changed lines are those outside a longest common subsequence of
// the two bodies. Every line of a function whose header the base lacks (new, or its signature
// changed) is changed. Lines outside functions are not listed.
fn changed_lines(base_path string, path string) map[int]bool {
	base_text := os.read_file(base_path) or {
		fail('cannot read ${base_path}: ${err}')
		return {}
	}
	text := os.read_file(path) or {
		fail('cannot read ${path}: ${err}')
		return {}
	}
	base_lines := base_text.replace('\r', '').split('\n')
	lines := text.replace('\r', '').split('\n')
	mut base_fns := map[string]FnInfo{}
	for f in parse_fns(base_lines) {
		base_fns[base_lines[f.start].trim_space()] = f
	}
	mut out := map[int]bool{}
	for f in parse_fns(lines) {
		header := lines[f.start].trim_space()
		b := base_fns[header] or {
			for i in f.start .. f.end + 1 {
				out[i + 1] = true
			}
			continue
		}
		kept := lcs_kept(base_lines[b.start..b.end + 1], lines[f.start..f.end + 1])
		for j, k in kept {
			if !k {
				out[f.start + j + 1] = true
			}
		}
	}
	return out
}

// norm_path is `path` made absolute and real, with `/` between its parts and none at its end:
// the form in which the tree, the mutant files and the commands are compared.
fn norm_path(path string) string {
	return os.real_path(path).replace('\\', '/').trim_right('/')
}

// names_path says whether `cmd` holds `path` as a whole path or as the start of a longer one:
// followed by nothing, a slash, a quote or a space, and not by more of a name (`tree` in `tree2`).
// `/` and `\` count as one, and on Windows, where names ignore case, so does case. Another
// spelling of the same folder (a short name, a link to it) is not seen.
fn names_path(cmd string, path string) bool {
	mut c := cmd.replace('\\', '/')
	mut p := path.replace('\\', '/')
	$if windows {
		c = c.to_lower()
		p = p.to_lower()
	}
	mut from := 0
	for from < c.len {
		at := from + (c[from..].index(p) or { break })
		end := at + p.len
		if end == c.len || c[end] in [`/`, `"`, `'`, ` `] {
			return true
		}
		from = at + 1
	}
	return false
}

// tree_skipped says whether `rel`, a path inside the tree with `/` between its parts, is left out
// of the copies and of the digest: its first part is `.git` or one of `skip`.
fn tree_skipped(rel string, skip []string) bool {
	first := rel.all_before('/')
	return first == '.git' || first in skip
}

// tree_digest is a hash of every path under `root` and of the bytes of every file, the skipped
// paths left out (and not walked). Two trees with one digest hold the same paths, and the same
// bytes in each file. A link counts by its name only; a file that cannot be read counts as such.
fn tree_digest(root string, skip []string) string {
	mut snap := map[string]string{}
	names := os.ls(root) or {
		fail('cannot list the tree ${root}: ${err}')
		return ''
	}
	for name in names {
		if tree_skipped(name, skip) {
			continue
		}
		full := os.join_path(root, name)
		if os.is_link(full) {
			snap[name] = 'l'
		} else if os.is_dir(full) {
			snap[name] = 'd'
			walk_tree(root, name, mut snap)
		} else {
			snap[name] = 'f'
		}
	}
	mut rels := snap.keys()
	rels.sort()
	mut parts := []string{cap: rels.len}
	for rel in rels {
		mut kind := snap[rel]
		if kind == 'f' {
			data := os.read_bytes(os.join_path(root, rel)) or { []u8{} }
			kind = if os.is_readable(os.join_path(root, rel)) {
				'f' + fnv1a.sum64(data).hex()
			} else {
				'unreadable'
			}
		}
		parts << '${rel}\x00${kind}'
	}
	return fnv1a.sum64_string(parts.join('\n')).hex()
}

// copy_into copies the tree at `from` into `to`, which it makes, leaving out the skipped names at
// the top. On Linux and macOS `cp -a` keeps links as links; on Windows a link is copied as what
// it points to. A failure stops the run with exit 2.
fn copy_into(from string, to string, skip []string) {
	os.mkdir_all(to) or { fail('cannot make ${to}: ${err}') }
	names := os.ls(from) or {
		fail('cannot list the tree ${from}: ${err}')
		return
	}
	for name in names {
		if tree_skipped(name, skip) {
			continue
		}
		src := os.join_path(from, name)
		dst := os.join_path(to, name)
		$if windows {
			if os.is_dir(src) {
				os.cp_all(src, dst, true) or { fail('cannot copy ${src}: ${err}') }
			} else {
				os.cp(src, dst) or { fail('cannot copy ${src}: ${err}') }
			}
		} $else {
			res := os.exec(['cp', '-a', src, dst])
			if res.exit_code != 0 {
				fail('cannot copy ${src}: ${res.output}')
			}
		}
	}
}

// run_in runs a spec command with `dir` as its current folder, under the time limit of
// `run_limited`; with `dir` empty, in vprobe's current folder.
fn run_in(dir string, cmd string) os.Result {
	if dir == '' {
		return run_limited(cmd)
	}
	$if windows {
		return run_limited('cd /d "${dir.replace('/', '\\')}" && ${cmd}')
	} $else {
		return run_limited('cd ${quoted(dir)} && ${cmd}')
	}
}

// JournalRow is one line of a mutate journal (JSON): the head, which holds the digest of the
// tree and of the commands (`head`); an unmutated run of the tests (`control`); the names a null
// mutant made fail (`null`, with `file`); or a finished mutant (`mutant`, with `key`).
struct JournalRow {
	kind     string
	digest   string
	key      string
	file     string
	line     int
	invalid  string
	exit     int
	names    []string
	first    string
	crash    string
	unstable []string
}

// journal_add appends `row` to the journal at `path` and closes the file, so that the row is on
// disk when the next run starts, whatever ends this one. A journal that cannot be written stops
// the run with exit 2.
fn journal_add(path string, row JournalRow) {
	mut f := os.open_append(path) or {
		fail('cannot write the journal ${path}: ${err}')
		return
	}
	f.writeln(json2.encode(row)) or { fail('cannot write the journal ${path}: ${err}') }
	f.close()
}

// MutateEvent is what a worker sends back: a finished mutant (`mutant`, with `index`), an
// unmutated run of the tests (`control`) or a null mutant's run (`null`, with `file`), each with
// its outcome in `run`; or `done`, when the queue is empty.
struct MutateEvent {
	kind     string
	index    int
	worker   int
	file     string
	run      MutantRun
	unstable []string
	secs     f64
}

// MutateWorker runs the tests in one folder: `dir`, a copy of `tree`, or, with `dir` empty, in
// place, in vprobe's current folder.
struct MutateWorker {
	id   int
	dir  string
	tree string
}

// path_of is where the mutant file `file` is in this worker's folder.
fn (w MutateWorker) path_of(file string) string {
	if w.dir == '' {
		return file
	}
	return os.join_path(w.dir, norm_path(file)[w.tree.len + 1..])
}

fn (w MutateWorker) run(cmd string) os.Result {
	return run_in(w.dir, cmd)
}

// control runs the unmutated tests once in this worker's folder, after `build` when the spec has
// one. A build that fails is reported in `run.invalid`.
fn (w MutateWorker) control(spec Spec, pattern string) MutateEvent {
	mut run := MutantRun{}
	if spec.build != '' {
		b := w.run(spec.build)
		if b.exit_code != 0 {
			run.invalid = 'the build fails: ${first_line(b.output)}'
			return MutateEvent{
				kind:   'control'
				worker: w.id
				run:    run
			}
		}
	}
	res := w.run(spec.test)
	run.exit = res.exit_code
	run.names = signature(res.output, pattern)
	run.first = first_line(res.output)
	run.crash = crash_line(res.output)
	return MutateEvent{
		kind:   'control'
		worker: w.id
		run:    run
	}
}

// write_mutated keeps `original` in `<file>.vprobe-orig` and writes `text` over `file`;
// `restore_file` undoes both. A file that cannot be written stops the run with exit 2.
fn write_mutated(file string, original string, text string) {
	os.write_file(file + '.vprobe-orig', original) or { fail('cannot write the backup: ${err}') }
	os.write_file(file, text) or { fail('cannot write ${file}: ${err}') }
}

// null_mutant appends a comment to `file` in this worker's folder, builds, runs the tests,
// restores the file, and reports the failing names. A file that cannot be read gives no names.
fn (w MutateWorker) null_mutant(spec Spec, pattern string, file string) MutateEvent {
	path := w.path_of(file)
	mut run := MutantRun{}
	original := os.read_file(path) or {
		return MutateEvent{
			kind:   'null'
			worker: w.id
			file:   file
			run:    run
		}
	}
	write_mutated(path, original, original + '\n// vprobe: null mutant\n')
	if spec.build != '' {
		w.run(spec.build)
	}
	res := w.run(spec.test)
	run.names = signature(res.output, pattern)
	restore_file(path, original)
	return MutateEvent{
		kind:   'null'
		worker: w.id
		file:   file
		run:    run
	}
}

// confirm runs the tests of a mutant that failed some (`run.names`) a second time, and keeps in
// `run.names` the names that fail in both runs. With a `confirm` command, only those tests run
// (`{tests}` is their names, joined by commas); when every name fails again, that is the
// confirmation. When one does not (a name the filter does not select, such as a helper's, or a
// test that fails only after another), the whole test command runs again, as without `confirm`.
// The second run never refutes a catch on its own: a name that fails in only one of the two full
// runs is returned as unstable.
fn (w MutateWorker) confirm(spec Spec, pattern string, mut run MutantRun) []string {
	if spec.confirm != '' {
		narrow := w.run(spec.confirm.replace('{tests}', run.names.join(',')))
		again_names := signature(narrow.output, pattern)
		if run.names.all(it in again_names) {
			return []string{}
		}
	}
	again := w.run(spec.test)
	names2 := signature(again.output, pattern)
	mut unstable := minus(run.names, names2)
	unstable << minus(names2, run.names)
	run.names = run.names.filter(it in names2)
	if run.names.len == 0 {
		run.exit = again.exit_code
		run.first = first_line(again.output)
	}
	return unstable
}

// apply applies mutant `m` in this worker's folder, builds, runs the tests (confirming a catch),
// and restores the file. It returns the outcome, the unstable names, and whether the mutant was
// applied at all (a file it cannot read, a line not there, or text not once on the line is not).
fn (w MutateWorker) apply(spec Spec, pattern string, m Mutant) (MutantRun, []string, bool) {
	mut run := MutantRun{}
	file := w.path_of(m.file)
	original := os.read_file(file) or {
		run.invalid = 'INVALID: cannot read the file'
		return run, []string{}, false
	}
	mut lines := original.split('\n')
	if m.line < 1 || m.line > lines.len {
		run.invalid = 'INVALID: no such line'
		return run, []string{}, false
	}
	hits := lines[m.line - 1].count(m.find)
	if m.find == '' || hits != 1 {
		run.invalid = 'INVALID: the text occurs ${hits} times on that line'
		return run, []string{}, false
	}
	lines[m.line - 1] = lines[m.line - 1].replace_once(m.find, m.replace)
	mut unstable := []string{}
	write_mutated(file, original, lines.join('\n'))
	if spec.build != '' {
		b := w.run(spec.build)
		if b.exit_code != 0 {
			run.invalid = 'INVALID: does not build (${first_line(b.output)})'
		}
	}
	if run.invalid == '' {
		res := w.run(spec.test)
		run.exit = res.exit_code
		run.names = signature(res.output, pattern)
		run.first = first_line(res.output)
		run.crash = crash_line(res.output)
		if res.exit_code != 0 && run.names.len == 0 && res.output.contains(': error: ') {
			run.invalid = 'INVALID: does not compile (${run.first})'
		} else if run.names.len > 0 && res.exit_code !in [124, 137, 139] {
			// A kill is confirmed by a second run of the same mutant. A test that fails in only
			// one of the two runs of the same mutant shows no kill of that mutant (cmd_mutate).
			unstable << w.confirm(spec, pattern, mut run)
		}
	}
	restore_file(file, original)
	return run, unstable, true
}

// control_every_of turns the spec's `control_every` into the number of applied mutants between two
// controls: 4 when it is 0 or left out, the number itself when it is positive, and 0 (never) for
// -1. Any other negative number is an error. It never returns a negative number.
fn control_every_of(raw int) !int {
	if raw == 0 {
		return 4
	}
	if raw == -1 {
		return 0
	}
	if raw < 0 {
		return error('"control_every" is ${raw}: use a positive number, -1 for no control between mutants, or leave it out for 4')
	}
	return raw
}

// control_due says whether a worker that has applied `tested` (at least 1) mutants runs a control
// now: `every` is positive, `tested` is a multiple of it, and jobs are left (`more`).
fn control_due(tested int, every int, more bool) bool {
	return every > 0 && tested % every == 0 && more
}

// mutate_worker takes jobs from `queue` until it is closed and empty, and sends each outcome to
// `out`: an index from 0 is a mutant, -1 - i the null mutant of `files[i]`. With `first_control`
// it first builds and runs the unmutated tests once. After every `every`th mutant it applied (4
// unless `control_every` says otherwise; never when `every` is 0), when jobs are left, it
// rebuilds the restored source and runs the unmutated tests again. It ends by sending `done`.
// After every other event it waits for `ack`, so that it never changes a file
// while vprobe handles that event: when the handling stops the run, the worker's file is restored.
fn mutate_worker(w MutateWorker, spec Spec, pattern string, files []string, first_control bool, every int, queue chan int, out chan MutateEvent, ack chan bool) {
	if first_control {
		report(out, ack, w.control(spec, pattern))
	}
	mut tested := 0
	for {
		job := <-queue or { break }
		if job < 0 {
			report(out, ack, w.null_mutant(spec, pattern, files[-1 - job]))
			continue
		}
		watch := time.new_stopwatch()
		run, unstable, applied := w.apply(spec, pattern, spec.mutants[job])
		report(out, ack, MutateEvent{
			kind:     'mutant'
			index:    job
			worker:   w.id
			run:      run
			unstable: unstable
			secs:     watch.elapsed().seconds()
		})
		if applied {
			tested++
		}
		if applied && control_due(tested, every, queue.len > 0) {
			// The source is restored, but the built program is still the mutant's: `control`
			// rebuilds it, or this control would test the last mutant and count its kills as
			// failing controls.
			report(out, ack, w.control(spec, pattern))
		}
	}
	out <- MutateEvent{
		kind:   'done'
		worker: w.id
	}
}

// ack_worker tells worker `id` that its event is handled. An id with no ack is a bug in vprobe:
// the run stops with exit 2.
fn ack_worker(acks map[int]chan bool, id int) {
	ack := acks[id] or {
		fail('no worker ${id}: an event named a worker vprobe did not start')
		return
	}
	ack <- true
}

// report sends `ev` to `out` and waits until vprobe has handled it (`ack`).
fn report(out chan MutateEvent, ack chan bool, ev MutateEvent) {
	out <- ev
	handled := <-ack or { false }
	_ = handled
}

// Controls gathers the unmutated runs of the tests: every exit code, how many runs each name
// failed in, and every crash line.
struct Controls {
mut:
	exits   []int
	failing map[string]int
	crashes []string
}

fn (mut c Controls) add(run MutantRun) {
	c.exits << run.exit
	if run.crash != '' {
		c.crashes << run.crash
	}
	for name in run.names {
		c.failing[name]++
	}
}

// as_run is the outcome a journal row holds.
fn (r JournalRow) as_run() MutantRun {
	return MutantRun{
		invalid: r.invalid
		exit:    r.exit
		names:   r.names
		first:   r.first
		crash:   r.crash
	}
}

// control_row is the journal row of an unmutated run.
fn control_row(run MutantRun) JournalRow {
	return JournalRow{
		kind:  'control'
		exit:  run.exit
		names: run.names
		first: run.first
		crash: run.crash
	}
}

// first_control_ok stops the run (exit 2) when an unmutated run before the mutants could not
// judge anything: its build failed, or the tests failed and no name matches `pattern`.
fn first_control_ok(run MutantRun, pattern string) {
	if run.invalid != '' {
		fail('${run.invalid}, before any mutant')
	}
	if run.exit != 0 && run.names.len == 0 {
		fail('the test command fails before any mutant and no failing test name matches fail_regex `${pattern}`: ${run.first}')
	}
}

// progress_state is a short account of a mutant's raw outcome for the progress line: it is not
// the verdict, which waits for every unmutated run.
fn progress_state(run MutantRun) string {
	if run.invalid != '' {
		return run.invalid
	}
	if run.names.len > 0 {
		return 'failing: ${sample(run.names, 3)}'
	}
	if run.exit == 0 {
		return 'passing'
	}
	return 'exit ${run.exit}'
}

fn cmd_mutate(given Spec, list_only bool, spec_path string) int {
	mut spec := given
	if spec.source != '' && spec.changed_from == '' {
		// rev 111: a hand-named `functions` list missed a changed function on vlang/v PR 31407.
		fail('"source" needs "changed_from": the file at the merge base (or the last mutation run), or an empty file for a new file, so every changed function gets generated mutants')
	}
	if spec.changed_from != '' {
		if spec.source == '' {
			fail('"changed_from" needs "source", the file it is an earlier revision of')
		}
		mut added := []string{}
		for name in changed_functions(spec.changed_from, spec.source) {
			if name !in spec.functions {
				spec.functions << name
				added << name
			}
		}
		println('Functions changed since `changed_from`, added to `functions`: ${if added.len > 0 {
			added.join(', ')
		} else {
			'none'
		}}')
		consts := changed_constant_mutants(spec.changed_from, spec.source)
		mut const_names := []string{}
		for m in consts {
			name := m.note.all_before(':').all_after('const ')
			if name !in const_names {
				const_names << name
			}
		}
		println('Integer constants changed since `changed_from`, each halved and doubled: ${if const_names.len > 0 {
			const_names.join(', ')
		} else {
			'none'
		}}')
		// rev 163: a changed constant with no planted bug is a row the pass fills by hand.
		skipped := changed_constants_skipped(spec.changed_from, spec.source)
		println('Constants changed since `changed_from` with no planted bug (fill their rows by hand): ${if skipped.len > 0 {
			skipped.join(', ')
		} else {
			'none'
		}}')
		println('')
		spec.mutants << consts
	}
	if spec.functions.len > 0 {
		if spec.source == '' {
			fail('"functions" needs "source", the file they are in')
		}
		mut generated := generate_mutants(spec.source, spec.functions)
		if spec.changed_lines_only {
			if spec.changed_from == '' {
				fail('"changed_lines_only" needs "changed_from", the revision the lines are compared with')
			}
			changed := changed_lines(spec.changed_from, spec.source)
			kept := generated.filter(it.line in changed)
			println('changed_lines_only: ${generated.len - kept.len} generated mutants on unchanged lines left out, ${kept.len} kept')
			println('')
			generated = kept.clone()
		}
		spec.mutants << generated
	}
	assign_mutant_keys(mut spec.mutants)
	if list_only {
		println('| # | key | file:line | mutant |')
		println('|---|---|---|---|')
		for i, m in spec.mutants {
			println('| ${i + 1} | ${m.key} | ${m.file}:${m.line} | `${m.find}` -> `${m.replace}` (${m.note}) |')
		}
		return 0
	}
	if spec.test == '' || spec.mutants.len == 0 {
		fail('mutate needs test and mutants')
	}
	// A failing V assert prints `file.v:LINE: fn name`, the test or a helper it called; a passing
	// test prints no name.
	pattern := if spec.fail_regex != '' { spec.fail_regex } else { r'\.v:\d+: fn \w+' }
	mut files := []string{}
	for m in spec.mutants {
		if m.file !in files {
			files << m.file
		}
	}
	// Where the tests run: in place, in the current folder, one mutant at a time; or, with `tree`,
	// in `jobs` copies of the tree at once, the tree itself never mutated.
	mut tree := ''
	mut jobs := 1
	if spec.tree != '' {
		tree = norm_path(spec.tree)
		if !os.is_dir(tree) {
			fail('"tree" is not a folder: ${spec.tree}')
		}
		jobs = if spec.jobs > 0 { spec.jobs } else { 4 }
		for file in files {
			if !os.is_file(file) || !norm_path(file).starts_with(tree + '/') {
				fail('the mutant file ${file} is not a file in the tree ${tree}: with "tree", every mutant file is in it')
			}
		}
		for cmd in [spec.test, spec.build, spec.confirm] {
			if cmd != '' && names_path(cmd, tree) {
				fail('the command `${cmd}` names the tree ${tree}: with "tree" every command runs in the tree or in a copy of it, so name the files of the tree relative to it')
			}
		}
	} else if spec.jobs > 1 {
		fail('"jobs" needs "tree", the folder the copies are made of')
	} else {
		for file in files {
			if os.exists(file + '.vprobe-orig') {
				fail('${file}.vprobe-orig exists: an earlier run stopped half way. Copy it back over ${file}, delete it, then rerun.')
			}
		}
	}
	// The journal: one row per unmutated run, null mutant and mutant, written as each ends. With
	// `tree` a rerun over the same tree and commands takes the mutants and null mutants from it;
	// without `tree` nothing says that a file the tests read is unchanged, so a rerun starts over.
	journal := spec_path + '.journal'
	mut digest := ''
	mut old_rows := []JournalRow{}
	mut resuming := false
	if tree != '' {
		digest = fnv1a.sum64_string([tree_digest(tree, spec.tree_skip), spec.test, spec.build,
			spec.confirm, pattern].join('\x00')).hex()
		if os.exists(journal) {
			lines := os.read_lines(journal) or { []string{} }
			head := if lines.len > 0 {
				json2.decode[JournalRow](lines[0]) or { JournalRow{} }
			} else {
				JournalRow{}
			}
			if head.kind == 'head' && head.digest == digest {
				resuming = true
				for line in lines[1..] {
					// A row cut short by a run that was killed while writing it is skipped.
					old_rows << json2.decode[JournalRow](line) or { continue }
				}
			} else {
				os.rm(journal + '.old') or {}
				os.mv(journal, journal + '.old') or {
					fail('cannot set aside the journal ${journal}: ${err}')
				}
				println('The journal is for another tree or spec: kept as ${journal}.old; every mutant runs.')
				println('')
			}
		}
	} else if os.exists(journal) {
		println('No "tree": the journal ${journal} is written again, not resumed from (a change to a file the tests read would not be seen).')
		println('')
	}
	if !resuming {
		os.rm(journal) or {}
		journal_add(journal, JournalRow{
			kind:   'head'
			digest: digest
		})
	}
	mut runs := []MutantRun{len: spec.mutants.len}
	mut have := []bool{len: spec.mutants.len}
	mut index_of := map[string]int{}
	for i, m in spec.mutants {
		index_of[m.key] = i
	}
	// The unmutated tests run before the mutants and once more after every `every`th one in each
	// folder (4 unless `control_every` says otherwise), and the mutants are judged at the end: a
	// test that fails in any unmutated run shows no kill.
	every := control_every_of(spec.control_every) or {
		fail(err.msg())
		0
	}
	mut ctl := Controls{}
	// The names that failed in only one of the two runs of each mutant: set aside for that mutant
	// only.
	mut unstable_of := [][]string{len: spec.mutants.len}
	mut null_names := []string{}
	mut nulls_done := []string{}
	mut resumed := 0
	for row in old_rows {
		match row.kind {
			'control' {
				ctl.add(row.as_run())
			}
			'null' {
				nulls_done << row.file
				null_names << minus(row.names, null_names)
			}
			'mutant' {
				i := index_of[row.key] or { continue }
				// The key leaves the line out (for dispositions); a row counts only for the same
				// mutant at the same place.
				if !have[i] && spec.mutants[i].file == row.file && spec.mutants[i].line == row.line {
					runs[i] = row.as_run()
					unstable_of[i] = row.unstable
					have[i] = true
					resumed++
				}
			}
			else {}
		}
	}
	if resumed > 0 {
		println('Resumed ${resumed} of ${spec.mutants.len} mutants from the journal ${journal}.')
		println('')
	}
	// The first unmutated runs: twice in place; or once in the tree, and then once in each copy,
	// all copies at once. A test that fails in a copy and not in the tree reads something the copy
	// does not have (a `.git`, a file in `tree_skip`) or shares something with the other copies (a
	// fixed path, a port), and would show as a kill or hide one: the run stops.
	home := MutateWorker{
		dir:  tree
		tree: tree
	}
	mut tree_names := []string{}
	for _ in 0 .. (if tree == '' { 2 } else { 1 }) {
		ev := home.control(spec, pattern)
		first_control_ok(ev.run, pattern)
		ctl.add(ev.run)
		journal_add(journal, control_row(ev.run))
		tree_names = ev.run.names.clone()
	}
	mut copies := []string{}
	if tree != '' {
		made := spec.work != '' && !os.exists(spec.work)
		work := norm_path(if spec.work != '' {
			os.mkdir_all(spec.work) or { fail('cannot make ${spec.work}: ${err}') }
			spec.work
		} else {
			make_default_work('vprobe_mutate')
		})
		inside := work == tree
			|| (work.starts_with(tree + '/') && !tree_skipped(work[tree.len + 1..], spec.tree_skip))
		if inside || tree.starts_with(work + '/') {
			if made {
				os.rmdir(work) or {}
			}
			fail('the work folder ${work} and the tree ${tree} hold one another: the copies would copy themselves or delete the tree. Name a work folder outside the tree, or one the tree leaves out in tree_skip.')
		}
		claim_work(work, 'the copies `copy_<n>`')
		sum := tree_digest(tree, spec.tree_skip)
		for n in 1 .. jobs + 1 {
			dir := work + '/copy_${n}'
			remove_tree(dir)
			copy_into(tree, dir, spec.tree_skip)
			if tree_digest(dir, spec.tree_skip) != sum {
				fail('the copy ${dir} differs from the tree ${tree}: a file changed while it was copied, or (on Windows) a link was copied as what it points to')
			}
			copies << dir
		}
	}
	mut workers := []MutateWorker{}
	if tree == '' {
		workers << MutateWorker{
			id: 1
		}
	}
	for n, dir in copies {
		workers << MutateWorker{
			id:   n + 1
			dir:  dir
			tree: tree
		}
	}
	queue := chan int{cap: spec.mutants.len + files.len + 1}
	out := chan MutateEvent{cap: 64}
	// Each worker's ack, by its id: the events name the worker by id.
	mut acks := map[int]chan bool{}
	mut threads := []thread{}
	for w in workers {
		ack := chan bool{cap: 1}
		acks[w.id] = ack
		threads << spawn mutate_worker(w, spec, pattern, files, tree != '', every, queue, out, ack)
	}
	if tree != '' {
		mut in_copy := []string{}
		for _ in 0 .. workers.len {
			ev := <-out
			first_control_ok(ev.run, pattern)
			ctl.add(ev.run)
			journal_add(journal, control_row(ev.run))
			for name in minus(ev.run.names, tree_names) {
				if name !in in_copy {
					in_copy << name
				}
			}
		}
		if in_copy.len > 0 {
			fail('these tests fail in a copy of the tree and not in the tree: ${in_copy.join(', ')}. They read something the copy leaves out (`.git`, a name in tree_skip) or share something with the other copies (a fixed path, a port). Make them pass in a copy, or run without "tree".')
		}
		for _, ack in acks {
			ack <- true
		}
	}
	if !ctl.exits.all(it == 0) && !spec.control_may_fail {
		fail('the test command fails before any mutant (exits ${ctl.exits}; ${sample(ctl.failing.keys(), 4)}). Use a green command, or set control_may_fail to judge by newly failing names.')
	}
	// A null mutant per file: a comment appended and nothing else. A test that fails under it
	// fails because the file was edited, not because of what a mutant changes.
	for i, file in files {
		if file !in nulls_done {
			queue <- -1 - i
		}
	}
	for i in 0 .. spec.mutants.len {
		if !have[i] {
			queue <- i
		}
	}
	queue.close()
	mut finished := resumed
	mut done_workers := 0
	for done_workers < workers.len {
		ev := <-out
		match ev.kind {
			'done' {
				done_workers++
			}
			'control' {
				if ev.run.invalid != '' {
					fail('${ev.run.invalid}, on the restored source')
				}
				ctl.add(ev.run)
				journal_add(journal, control_row(ev.run))
				ack_worker(acks, ev.worker)
			}
			'null' {
				null_names << minus(ev.run.names, null_names)
				journal_add(journal, JournalRow{
					kind:  'null'
					file:  ev.file
					names: ev.run.names
				})
				ack_worker(acks, ev.worker)
			}
			else {
				m := spec.mutants[ev.index]
				runs[ev.index] = ev.run
				unstable_of[ev.index] = ev.unstable
				finished++
				journal_add(journal, JournalRow{
					kind:     'mutant'
					key:      m.key
					file:     m.file
					line:     m.line
					invalid:  ev.run.invalid
					exit:     ev.run.exit
					names:    ev.run.names
					first:    ev.run.first
					crash:    ev.run.crash
					unstable: ev.unstable
				})
				eprintln('[${finished}/${spec.mutants.len}] ${m.key} ${os.base(m.file)}:${m.line} ${progress_state(ev.run)} (${ev.secs:.0f} s, folder ${ev.worker})')
				ack_worker(acks, ev.worker)
			}
		}
	}
	for th in threads {
		th.wait()
	}
	for dir in copies {
		remove_tree(dir)
	}
	if tree == '' && spec.build != '' {
		run_limited(spec.build)
	}
	for i, m in spec.mutants {
		what := '`${m.find}` -> `${m.replace}`' + if m.note != '' { ' (${m.note})' } else { '' }
		runs[i].row = '| ${i + 1} | ${m.file}:${m.line} | ${what} |'
	}
	control_exits := ctl.exits.clone()
	failing_runs := ctl.failing.clone()
	control_crashes := ctl.crashes.clone()
	mut ignored := spec.ignore_tests.clone()
	mut flaky := []string{}
	for name, count in failing_runs {
		if name !in ignored {
			ignored << name
		}
		if count < control_exits.len {
			flaky << name
		}
	}
	cadence := match every {
		4 { '' }
		0 { '; no control between mutants' }
		else { '; a control after every ${every} mutants' }
	}
	println('# mutants: ${spec.mutants.len}; the unmutated tests ran ${control_exits.len} times, exits ${control_exits}${cadence}')
	// rev 119: when the unmutated tests reach the time limit, the limit says nothing about a mutant:
	// a mutant that reaches it too was slow like the code, not stopped by what it changed.
	control_timed_out := control_exits.any(it in [124, 137])
	if control_timed_out {
		println('TIME LIMIT: an unmutated run of the tests reached the ${limit_secs} s limit (exits ${control_exits}), so a mutant that reached it too is untested, not killed. Run fewer copies at once or on a faster filesystem, and rerun.')
	}
	if ignored.len > 0 {
		println('Failing without a mutant (or listed in ignore_tests), so they show no kill: ${ignored.join(', ')}')
	}
	if flaky.len > 0 {
		println('FLAKY, failed in one run and passed in another run of the same code: ${flaky.join(', ')}. Report it.')
	}
	edit_only := minus(null_names, ignored)
	if edit_only.len > 0 {
		println('Failing whenever the file is edited (a comment appended, nothing else), so they show no kill: ${edit_only.join(', ')}. Report it: such a test depends on the source file, not on the code.')
		ignored << edit_only
	}
	// A name that failed in only one of a mutant's two runs shows no kill of that mutant, and only
	// of that one: the mutant may be what makes the test unstable.
	mut unstable_rows := []string{}
	for i, names in unstable_of {
		left := minus(names, ignored)
		if left.len > 0 {
			unstable_rows << '#${i + 1} ${left.join(', ')}'
		}
	}
	if unstable_rows.len > 0 {
		println('Failed in one of the two runs with a mutant, so they show no kill of that mutant (the mutant may make the test unstable, or the test is flaky): ${unstable_rows.join('; ')}')
	}
	println('')
	println('| # | file:line | mutant | result |')
	println('|---|---|---|---|')
	mut survived := 0
	mut untested := 0
	mut unstable_count := 0
	mut kills := map[string]int{}
	mut survivors := map[int]Mutant{}
	mut not_applicable := 0
	for i, run in runs {
		mut verdict := run.invalid
		if verdict.starts_with('INVALID: does not') && spec.mutants[i].note.contains(': the loop sees ') {
			// A generated loop cut over a map or an iterator cannot be sliced: nothing to test.
			verdict = 'NOT APPLICABLE (the iterable cannot be sliced: a map or an iterator)'
			not_applicable++
		} else if verdict.starts_with('INVALID: does not')
			&& spec.mutants[i].note.ends_with(': the look is at the first entry only') {
			// The name is a map, which has no slice: nothing to test.
			verdict = 'NOT APPLICABLE (the look at the first entry does not compile: a map?)'
			not_applicable++
		} else if verdict.starts_with('INVALID: does not')
			&& spec.mutants[i].note.ends_with(': the append is dropped') {
			// One line of a longer expression (`x := a |`, then `b << 8`) cannot go alone.
			verdict = 'NOT APPLICABLE (the dropped append does not compile: part of an expression?)'
			not_applicable++
		} else if verdict != '' {
			untested++
		}
		if verdict == '' && run.exit in [124, 137] && control_timed_out {
			// The code itself reached the limit in an unmutated run, so the limit is no evidence of a
			// hang, and a test this run failed or crashed in may be one the unmutated runs never got
			// to: the run is not judged at all.
			verdict = 'TIMEOUT, not a kill: the unmutated tests reached the time limit too'
			untested++
		}
		if verdict == '' {
			newly := minus(run.names, ignored)
			if newly.len > 0 {
				verdict = 'KILLED by ${sample(newly, 6)}'
				for name in newly {
					kills[name]++
				}
			} else if run.crash != '' && run.crash !in control_crashes {
				// The test program died part way: the tests after that point never ran.
				verdict = 'KILLED (the tests crashed: ${run.crash})'
			} else if run.exit in [124, 137, 139] {
				// `timeout` ended it, or a signal did: a hang or a crash, whatever failed before it.
				verdict = 'KILLED (exit ${run.exit}: the tests hung or crashed)'
			} else if (run.exit == 0 || run.names.len > 0) && minus(unstable_of[i], ignored).len > 0 {
				// One run of the mutant passed but for the ignored tests, and a test failed in the
				// other: neither a kill nor a survivor. When both runs failed under different names
				// and no name failed in both, the mutant is killed (below). When an ignored test
				// failed in both, the two runs' other names are not told apart, so a mutant whose
				// runs each failed another test reads UNSTABLE too.
				verdict = 'UNSTABLE: ${sample(minus(unstable_of[i], ignored), 6)} failed in one of two runs'
				unstable_count++
			} else if run.exit == 0 || run.names.len > 0 {
				// Green, or only the tests that fail without the mutant too.
				verdict = '**SURVIVED**'
				survived++
				survivors[i + 1] = spec.mutants[i]
			} else {
				// A failure with no test name: a crash or a timeout.
				verdict = 'KILLED (exit ${run.exit}, no test named: ${run.first})'
			}
		}
		println('${run.row} ${verdict} |')
	}
	println('')
	println('${survived} survived. A survivor is a line no test checks; a mutant killed only by a test of something else is a gap too.')
	if not_applicable > 0 {
		println('${not_applicable} generated mutants do not apply: a loop cut over a map or an iterator, or a look at a first entry or a dropped append that does not compile.')
	}
	if untested > 0 {
		println('${untested} could not be tested (the INVALID and TIMEOUT rows): they are neither killed nor survived. Correct them and rerun.')
	}
	if unstable_count > 0 {
		println('${unstable_count} are UNSTABLE: a test failed in only one of the two runs with the mutant, so they are neither killed nor survived. Rerun them; one that stays UNSTABLE needs a look by hand.')
	}
	for name, count in kills {
		if count >= 3 {
			println('`${name}` is among the killers of ${count} mutants: if they are unrelated, check that it is not flaky (rerun, or list it in ignore_tests).')
		}
	}
	if survivors.len > 0 {
		if spec.dispositions == '' {
			println('')
			println('Every survivor needs its own disposition. Write one `id<TAB>key<TAB>kind<TAB>reason` row per survivor to a file and name it in `dispositions`, then rerun (rev 111). The key is printed below; it ties the row to its mutant when the ids change (rev 125). kind is finding, stated (the reason quotes the docs sentence in double quotes), limit, or equivalent (the reason quotes, in backticks, the code elsewhere in the file that makes the mutant change nothing, or, for a fact outside the file, holds `probe: <command> => "<text>"`: the command runs in `tree` (else the current folder) and must exit 0 and print the text; rev 170). One row per id: no ranges.')
			for id, m in survivors {
				println('${id}\t${m.key}\t?\t${m.note}')
			}
			survived++
		} else {
			// A probe runs where the tests do: in the tree, which no mutant changes.
			bad := check_dispositions(spec.dispositions, survivors, tree)
			if bad > 0 {
				println('${bad} disposition problems: the run is not complete until each is fixed.')
				survived++
			}
		}
	}
	// A mutant that was not tested, or tested with an unstable result, is not a killed mutant.
	return if survived > 0 || untested > 0 || unstable_count > 0 { 1 } else { 0 }
}

struct FnInfo {
	name         string
	start        int // index of the header line
	end          int // index of the closing brace line
	is_bool      bool
	first_string bool
}

struct CallSite {
mut:
	id     int
	line   int // index of the line
	start  int
	end    int // index after the closing parenthesis
	name   string
	arg1   string
	caller string
}

// parse_fns lists the top-level functions of a V file: name, lines, whether it returns a plain
// `bool`, and whether its first parameter is a string.
fn parse_fns(lines []string) []FnInfo {
	mut out := []FnInfo{}
	mut i := 0
	for i < lines.len {
		line := lines[i]
		if line.starts_with('fn ') || line.starts_with('pub fn ') {
			mut end := i
			for end < lines.len - 1 && lines[end] != '}' {
				end++
			}
			name := fn_name(line)
			after_name := line.all_after(name + '(')
			first := after_name.all_before(')').all_before(',').trim_space()
			ret := after_name.all_after(')').trim_space().trim_right('{').trim_space()
			out << FnInfo{
				name:         name
				start:        i
				end:          end
				is_bool:      ret == 'bool'
				first_string: first.ends_with(' string')
			}
			i = end
		}
		i++
	}
	return out
}

fn is_ident_char(c u8) bool {
	return c.is_alnum() || c == `_`
}

// matching_paren returns the index of the parenthesis that closes the one at `open`, or -1 when it
// is not on this line. It reads from `open`, so a call inside a `${...}` of a string is matched too.
fn matching_paren(line string, open int) int {
	mut depth := 0
	view, _ := code_view(line[open..])
	for i, ch in view.bytes() {
		if ch in [`(`, `[`] {
			depth++
		} else if ch in [`)`, `]`] {
			depth--
			if depth == 0 {
				return open + i
			}
		}
	}
	return -1
}

// find_calls lists the calls of plain function `name` on one line. A call inside the arguments of
// another listed call is left alone.
fn find_calls(line string, name string) []CallSite {
	mut out := []CallSite{}
	needle := name + '('
	mut i := 0
	for i + needle.len <= line.len {
		if line[i..i + needle.len] == needle
			&& (i == 0 || (!is_ident_char(line[i - 1]) && line[i - 1] != `.`)) {
			open := i + needle.len - 1
			close := matching_paren(line, open)
			if close > 0 {
				args := line[open + 1..close]
				mut arg1 := args
				mut depth := 0
				view, _ := code_view(args)
				for k, ch in view.bytes() {
					if ch in [`(`, `[`] {
						depth++
					} else if ch in [`)`, `]`] {
						depth--
					} else if ch == `,` && depth == 0 {
						arg1 = args[..k]
						break
					}
				}
				out << CallSite{
					start: i
					end:   close + 1
					name:  name
					arg1:  arg1.trim_space()
				}
				i = close + 1
				continue
			}
		}
		i++
	}
	return out
}

// input_class folds an argument into its shape: the file name alone, the running account's id as
// `<me>`, long hex runs as `<hex>`, other digit runs as `#`, and every word that is not one the
// traced functions themselves spell out as `a`.
fn input_class(arg string, me string, keep []string) string {
	name := arg.all_after_last('/').all_after_last('\\')
	mut out := []string{}
	mut i := 0
	for i < name.len {
		ch := name[i]
		if ch.is_alnum() || ch == `_` {
			mut j := i
			for j < name.len && (name[j].is_alnum() || name[j] == `_`) {
				j++
			}
			word := name[i..j]
			if word == me && me != '' {
				out << '<me>'
			} else if word.bytes().all(it.is_digit()) {
				out << '#'
			} else if word.len >= 16 && word.bytes().all(it.is_hex_digit()) {
				out << '<hex>'
			} else if word in keep {
				out << word
			} else {
				out << 'a'
			}
			i = j
		} else {
			out << ch.ascii_str()
			i++
		}
	}
	return out.join('')
}

fn restore_file(path string, original string) {
	os.write_file(path, original) or { fail('COULD NOT RESTORE ${path}: ${err}') }
	back := os.read_file(path) or { '' }
	if back != original {
		fail('COULD NOT RESTORE ${path}: copy ${path}.vprobe-orig back by hand')
	}
	os.rm(path + '.vprobe-orig') or {}
}

// cmd_trace runs the tests once over an instrumented copy of `source` and prints, for each traced
// function, which shapes of input reached it through which caller, and in which tests.
fn cmd_trace(spec Spec) int {
	if spec.source == '' || spec.test == '' || spec.functions.len == 0 {
		fail('trace needs source, functions and test')
	}
	for path in [spec.source, spec.test_file] {
		if path != '' && os.exists(path + '.vprobe-orig') {
			fail('${path}.vprobe-orig exists: an earlier run stopped half way. Copy it back over ${path}, delete it, then rerun.')
		}
	}
	original := os.read_file(spec.source) or {
		fail('cannot read ${spec.source}: ${err}')
		return 2
	}
	mut lines := original.replace('\r\n', '\n').split('\n')
	fns := parse_fns(lines)
	mut by_name := map[string]FnInfo{}
	for f in fns {
		by_name[f.name] = f
	}
	for name in spec.functions {
		if name !in by_name {
			fail('no function ${name} in ${spec.source}')
		}
		if !by_name[name].is_bool {
			fail('${name} does not return a plain bool: trace follows bool functions only')
		}
	}
	// The traced set: the named functions, and every bool function that calls one of the set.
	mut traced := spec.functions.clone()
	for {
		mut grew := false
		for f in fns {
			if !f.is_bool || f.name in traced {
				continue
			}
			for k in f.start + 1 .. f.end {
				if lines[k].trim_space().starts_with('//') {
					continue
				}
				if traced.any(find_calls(lines[k], it).len > 0) {
					traced << f.name
					grew = true
					break
				}
			}
		}
		if !grew {
			break
		}
	}
	// Words the named functions spell out in their own string literals stay visible in a class.
	// Split on the quote, the odd pieces are the insides of the literals.
	mut keep := []string{}
	for name in spec.functions {
		f := by_name[name]
		for k in f.start .. f.end {
			for n, piece in lines[k].split("'") {
				if n % 2 == 0 {
					continue
				}
				for word in piece.split_any('.-_ /\\') {
					if word.len >= 3 && word.bytes().all(it.is_letter()) && word !in keep {
						keep << word
					}
				}
			}
		}
	}
	mut sites := map[int]CallSite{}
	for f in fns {
		for k in f.start + 1 .. f.end {
			if lines[k].trim_space().starts_with('//') {
				continue
			}
			mut found := []CallSite{}
			for name in traced {
				found << find_calls(lines[k], name)
			}
			found.sort(a.start < b.start)
			for n, _ in found {
				found[n].id = (k + 1) * 10 + n
				found[n].line = k
				found[n].caller = f.name
			}
			for n := found.len - 1; n >= 0; n-- {
				site := found[n]
				// The first argument is written out a second time to be printed, so it is
				// evaluated twice: the traced functions take a name or a path, not a side effect.
				shown := if by_name[site.name].first_string && site.arg1 != '' {
					site.arg1
				} else {
					"''"
				}
				call := lines[k][site.start..site.end]
				lines[k] = lines[k][..site.start] +
					'vprobe_out(${site.id}, ${shown}, vprobe_in(${site.id}) && ${call})' +
					lines[k][site.end..]
				sites[site.id] = site
			}
		}
	}
	if sites.len == 0 {
		fail('no call of ${traced.join(', ')} found in ${spec.source}')
	}
	lines << 'fn vprobe_in(site int) bool {'
	lines << "\teprintln('VPROBE|in|\${site}')"
	lines << '\treturn true'
	lines << '}'
	lines << ''
	lines << 'fn vprobe_out(site int, arg string, res bool) bool {'
	lines << "\teprintln('VPROBE|out|\${site}|\${res}|\${arg}')"
	lines << '\treturn res'
	lines << '}'
	lines << ''
	mut test_original := ''
	if spec.test_file != '' {
		test_original = os.read_file(spec.test_file) or {
			fail('cannot read ${spec.test_file}: ${err}')
			return 2
		}
		mut marked := []string{}
		for line in test_original.replace('\r\n', '\n').split('\n') {
			marked << line
			if line.starts_with('fn test_') && line.trim_space().ends_with('{') {
				marked << "\teprintln('VPROBE|test|${fn_name(line)}')"
			}
		}
		os.write_file(spec.test_file + '.vprobe-orig', test_original) or {
			fail('cannot write the backup: ${err}')
		}
		os.write_file(spec.test_file, marked.join('\n')) or {
			fail('cannot write ${spec.test_file}: ${err}')
		}
	}
	os.write_file(spec.source + '.vprobe-orig', original) or { fail('cannot write the backup: ${err}') }
	os.write_file(spec.source, lines.join('\n')) or { fail('cannot write ${spec.source}: ${err}') }
	res := run_limited(spec.test)
	restore_file(spec.source, original)
	if spec.test_file != '' {
		restore_file(spec.test_file, test_original)
	}
	me := $if windows {
		''
	} $else {
		os.getuid().str()
	}
	mut test := '(before any test)'
	mut tests := []string{}
	mut stack := []int{}
	mut hits := map[string][]string{} // function|class|result@root -> tests
	mut examples := map[string]string{} // function|class|result -> one argument
	mut roots := map[string][]int{} // function -> root sites that reached it
	mut reached := map[int]bool{}
	mut events := 0
	for line in res.output.split_into_lines() {
		if !line.starts_with('VPROBE|') {
			continue
		}
		parts := line.split('|')
		events++
		if parts[1] == 'test' && parts.len >= 3 {
			test = parts[2]
			tests << test
			stack.clear()
		} else if parts[1] == 'in' && parts.len >= 3 {
			// Only a line the instrumented code printed: a known site, written as digits.
			if parts[2].bytes().all(it.is_digit()) && parts[2].int() in sites {
				stack << parts[2].int()
			}
		} else if parts[1] == 'out' && parts.len >= 5 {
			if !parts[2].bytes().all(it.is_digit()) {
				continue
			}
			id := parts[2].int()
			at := stack.last_index(id)
			if at >= 0 {
				stack = stack[..at].clone()
			}
			site := sites[id] or { continue }
			root := if stack.len > 0 { stack[0] } else { id }
			reached[id] = true
			reached[root] = true
			if site.name !in spec.functions {
				continue
			}
			if root !in roots[site.name] {
				roots[site.name] << root
			}
			arg := parts[4..].join('|')
			if arg == '' {
				continue
			}
			key := '${site.name}|${input_class(arg, me, keep)}|${parts[3]}'
			if key !in examples {
				examples[key] = arg.all_after_last('/')
			}
			slot := '${key}@${root}'
			if test !in hits[slot] {
				hits[slot] << test
			}
		}
	}
	if events == 0 {
		fail('the test run printed no trace line. Did the instrumented file compile? First line: ${first_line(res.output)}')
	}
	place := fn [sites] (id int) string {
		site := sites[id] or { return '${id}' }
		return '${site.caller}:${site.line + 1}'
	}
	println('# trace: ${sites.len} call sites of ${traced.join(', ')}; ${tests.len} tests ran (exit ${res.exit_code})')
	println('A class is the shape of an argument: `<me>` is the running account, `#` other digits, `<hex>` a long hex run, `a` any other word.')
	mut unreached := []string{}
	for id, _ in sites {
		if !reached[id] {
			unreached << place(id)
		}
	}
	unreached.sort()
	if unreached.len > 0 {
		println('Call sites no test reached: ${unreached.join(', ')}')
	}
	mut gaps := []string{}
	mut refused_gaps := 0
	for name in spec.functions {
		println('')
		println('## ${name}')
		mut via := roots[name].clone()
		via.sort()
		println('Reached through: ${via.map(place(it)).join(', ')}')
		println('')
		println('| input class | example | result | through (tests) | never through |')
		println('|---|---|---|---|---|')
		mut keys := examples.keys().filter(it.starts_with(name + '|'))
		keys.sort()
		for key in keys {
			parts := key.split('|')
			mut seen := []string{}
			mut never := []string{}
			for root in via {
				found := hits['${key}@${root}']
				if found.len > 0 {
					seen << '${place(root)} (${found.len}: ${sample(found, 2)})'
				} else {
					never << place(root)
				}
			}
			println('| `${parts[1]}` | `${examples[key]}` | ${parts[2]} | ${seen.join('; ')} | ${never.join(', ')} |')
			if never.len == 0 {
				continue
			}
			if parts[2] == 'true' {
				gaps << '`${name}` accepts `${parts[1]}` (such as `${examples[key]}`); no test brings that input through: ${never.join(', ')}.'
			} else {
				refused_gaps++
			}
		}
	}
	println('')
	println('## Gaps: an accepted input that one caller is tested with and another never sees (${gaps.len})')
	println('Each line is a missing test, or a caller that cannot receive that input: say which, per line.')
	for gap in gaps {
		println('- ${gap}')
	}
	if refused_gaps > 0 {
		println('${refused_gaps} more rows are refused inputs some caller never sees: the "never through" column of the tables.')
	}
	println('Only tests that run the code in their own process are seen; a test that starts a separately built program shows nothing here.')
	return if gaps.len > 0 || unreached.len > 0 { 1 } else { 0 }
}

// calls_name reports whether `text` calls the function or method `name`.
fn calls_name(text string, name string) bool {
	needle := name + '('
	mut from := 0
	for {
		at := text.index_after(needle, from) or { return false }
		if at == 0 || !is_ident_char(text[at - 1]) {
			return true
		}
		from = at + 1
	}
	return false
}

// cmd_siblings compares the sites of one situation. A site is a line that holds a marker: a text
// from the spec, or without `markers` a call of any local function that several functions call,
// one of them newly since `changed_from`. For every local function that one site's function calls
// near the site and did not call at the base, it prints the sites that lack it, near them,
// elsewhere in their function, and in the functions they call near the site. Each is a row to
// answer: the check is not needed there (say why), or it is missing.
fn cmd_siblings(spec Spec) int {
	if spec.source == '' || spec.changed_from == '' {
		fail('siblings needs source and changed_from')
	}
	text := os.read_file(spec.source) or {
		fail('cannot read ${spec.source}: ${err}')
		return 2
	}
	lines := text.replace('\r', '').split('\n')
	fns := parse_fns(lines)
	now := fn_bodies(spec.source)
	old := fn_bodies(spec.changed_from)
	window := if spec.window > 0 { spec.window } else { 12 }
	for name in spec.functions {
		if name !in now {
			fail('no function ${name} in ${spec.source}')
		}
	}
	// What each function calls, and which of those calls it did not make at the base.
	mut newly := map[string][]string{}
	mut callers := map[string][]string{}
	for f in fns {
		body := lines[f.start + 1..f.end].filter(!it.trim_space().starts_with('//')).join('\n')
		before := (old[f.name] or { '' }).all_after('\n')
		for name, _ in now {
			if name == f.name || !calls_name(body, name) {
				continue
			}
			if f.name !in callers[name] {
				callers[name] << f.name
			}
			if !calls_name(before, name) && name !in newly[f.name] {
				newly[f.name] << name
			}
		}
	}
	// Without markers, every local function that several functions call, one of them newly, marks a
	// situation: its call sites are the siblings.
	mut markers := spec.markers.clone()
	auto := markers.len == 0
	if auto {
		for name, who in callers {
			if who.len >= 2 && who.any(name in newly[it]) {
				markers << name
			}
		}
		markers.sort()
	}
	println('# siblings: what the sites of one situation do near it, and which of them lack a call the others gained')
	println('A site is a line that holds the marker; "near" is ${window} lines either side, inside its function.')
	println('')
	mut absent := 0
	mut singles := []string{}
	for marker in markers {
		mut order := []string{}
		mut hits := map[string][]int{}
		mut near := map[string]map[string]int{}
		for f in fns {
			if spec.functions.len > 0 && f.name !in spec.functions {
				continue
			}
			for i in f.start + 1 .. f.end {
				if lines[i].trim_space().starts_with('//') {
					continue
				}
				// `a<or>b` names one situation that the code reaches through different calls.
				found := if auto {
					calls_name(lines[i], marker)
				} else {
					marker.split('<or>').any(it != '' && lines[i].contains(it))
				}
				if !found {
					continue
				}
				if f.name !in order {
					order << f.name
				}
				hits[f.name] << i + 1
				lo := if i - window > f.start + 1 { i - window } else { f.start + 1 }
				hi := if i + window + 1 < f.end { i + window + 1 } else { f.end }
				for k in lo .. hi {
					if lines[k].trim_space().starts_with('//') {
						continue
					}
					for name, _ in now {
						if name == f.name || (auto && name == marker) || !calls_name(lines[k], name) {
							continue
						}
						if name !in near[f.name] {
							near[f.name][name] = k + 1
						}
					}
				}
			}
		}
		if order.len < 2 {
			singles << marker
			continue
		}
		mut columns := []string{}
		for fname in order {
			for name, _ in near[fname] {
				if name in newly[fname] && name !in columns {
					columns << name
				}
			}
		}
		columns.sort()
		mut rows := []string{}
		for column in columns {
			mut has := []string{}
			mut lacks := []string{}
			for fname in order {
				if fname == column {
					continue
				}
				at := near[fname][column]
				if at > 0 {
					has << '${fname}:${at}'
					continue
				}
				// Elsewhere in the function, or in a function called near the site, counts as reached.
				mut reached := calls_name((now[fname] or { '' }).all_after('\n'), column)
				for callee, _ in near[fname] {
					if reached {
						break
					}
					reached = calls_name((now[callee] or { '' }).all_after('\n'), column)
				}
				if !reached {
					lacks << fname
				}
			}
			if lacks.len > 0 {
				absent += lacks.len
				rows << '- `${column}`: near it in ${has.join(', ')}; NOT in ${lacks.join(', ')}'
			}
		}
		if rows.len == 0 {
			continue
		}
		mut sites := []string{}
		for fname in order {
			sites << '${fname}:${hits[fname].map(it.str()).join(',')}'
		}
		println('## sites of `${marker}`: ${sites.join('; ')}')
		for row in rows {
			println(row)
		}
		println('')
	}
	if singles.len > 0 {
		println('One site only, nothing to compare: ${singles.map('`${it}`').join(', ')}')
	}
	println('${absent} rows: a call one site gained that a sibling site lacks.')
	println('Each needs an answer: not needed at that site (why), or missing.')
	return if absent > 0 { 1 } else { 0 }
}

// EquivalentProbe is the `probe: <command> => "<text>"` part of an `equivalent` reason.
struct EquivalentProbe {
	cmd  string
	text string
}

// equivalent_probe returns the probe a reason names, or none when it names none or leaves the
// command or the text empty. The text ends at the next double quote, so it holds none.
fn equivalent_probe(reason string) ?EquivalentProbe {
	start := reason.index('probe: ') or { return none }
	rest := reason[start + 'probe: '.len..]
	arrow := rest.index(' => "') or { return none }
	after := rest[arrow + ' => "'.len..]
	end := after.index('"') or { return none }
	probe := EquivalentProbe{
		cmd:  rest[..arrow].trim_space()
		text: after[..end]
	}
	if probe.cmd == '' || probe.text == '' {
		return none
	}
	return probe
}

// check_dispositions reads `id<TAB>key<TAB>kind<TAB>reason` rows and prints every survivor
// without one, every range or list in place of one id, every row whose key is not that id's
// mutant, and every reason that does not hold what its kind needs. The key is checked because
// ids are places in the list: when a new mutant kind renumbered it (rev 125), rows written for
// other mutants covered five survivors of a run on branch `claude/quic-anti-deadlock-pto`.
// An `equivalent` row must quote, in backticks, code that is on another line of the
// mutant's file: on vlang/v PR 31407 a reviewer filed a real gap (a dropped
// `words.all(...)` clause) in a bulk "equivalent by reading" range. Since rev 170 the reason may
// instead hold `probe: <command> => "<text>"`, for a fact outside the file (a compiler flag that
// implies another, what an OS call returns): the command runs in `dir` under the time limit, and
// the row holds only when it exits 0 and prints the text. It returns the problem count.
fn check_dispositions(path string, survivors map[int]Mutant, dir string) int {
	text := os.read_file(path) or {
		println('cannot read dispositions ${path}: ${err}')
		return 1
	}
	mut bad := 0
	mut seen := map[int]bool{}
	for n, raw in text.split_into_lines() {
		line := raw.trim_space()
		if line == '' || line.starts_with('#') {
			continue
		}
		fields := raw.split('\t')
		if fields.len < 4 || fields[3].trim_space() == '' {
			println('${path}:${n + 1}: needs id, key, kind and reason separated by tabs (the key is printed beside each survivor; rev 125)')
			bad++
			continue
		}
		id_text := fields[0].trim_space()
		if !id_text.bytes().all(it.is_digit()) {
			println('${path}:${n + 1}: `${id_text}` is not one id: each survivor gets its own row')
			bad++
			continue
		}
		id := id_text.int()
		if id in seen {
			println('${path}:${n + 1}: ${id} has a row already: one row per survivor')
			bad++
			continue
		}
		key := fields[1].trim_space()
		kind := fields[2].trim_space()
		reason := fields[3..].join(' ').trim_space()
		m := survivors[id] or {
			println('${path}:${n + 1}: ${id} did not survive this run')
			bad++
			continue
		}
		if key != m.key {
			mut now := ''
			for other_id, other in survivors {
				if other.key == key {
					now = "; the row's mutant is now ${other_id}"
				}
			}
			println('${path}:${n + 1}: ${id} is now ${m.key} (${m.note}), not ${key}${now}: read the row again for the mutant it names')
			bad++
			continue
		}
		seen[id] = true
		match kind {
			'finding', 'limit' {}
			'stated' {
				if reason.count('"') < 2 {
					println('${path}:${n + 1}: ${id} is `stated` but quotes no sentence')
					bad++
				}
			}
			'equivalent' {
				if m.note.ends_with(': the release is dropped') {
					// Nothing makes a release redundant: without it the program holds more over time.
					println('${path}:${n + 1}: ${id} is `equivalent`, but a dropped release is never equivalent: file it as finding or limit')
					bad++
					continue
				}
				if probe := equivalent_probe(reason) {
					res := run_in(dir, probe.cmd)
					if res.exit_code != 0 {
						println('${path}:${n + 1}: ${id} is `equivalent`, but its probe `${probe.cmd}` exited ${res.exit_code}: ${res.output.trim_space().limit(300)}')
						bad++
					} else if !res.output.contains(probe.text) {
						println('${path}:${n + 1}: ${id} is `equivalent`, but its probe `${probe.cmd}` did not print "${probe.text}": ${res.output.trim_space().limit(300)}')
						bad++
					}
					continue
				}
				source := os.read_lines(m.file) or { []string{} }
				mut found := false
				parts := reason.split('`')
				for k := 1; k < parts.len; k += 2 {
					quote := parts[k].trim_space()
					if quote == '' {
						continue
					}
					for ln, code in source {
						// The code that makes the mutant redundant is on another line.
						if ln + 1 != m.line && code.contains(quote) {
							found = true
						}
					}
				}
				if !found {
					println('${path}:${n + 1}: ${id} is `equivalent` but quotes no code of ${os.base(m.file)} (other than the mutated text) that makes `${m.find}` redundant')
					bad++
				}
			}
			else {
				println('${path}:${n + 1}: kind `${kind}` is not finding, stated, limit or equivalent')
				bad++
			}
		}
	}
	for id, m in survivors {
		if id !in seen {
			println('survivor ${id} has no disposition (${m.key}, ${m.note})')
			bad++
		}
	}
	if bad == 0 {
		println('Every survivor has a disposition (${survivors.len}).')
	}
	return bad
}

// expand_choices expands every `{a|b}` in `seq` into one string per choice.
fn expand_choices(seq string) []string {
	mut start := -1
	mut end := -1
	mut from := 0
	for {
		open := seq.index_after('{', from) or { return [seq] }
		close := seq.index_after('}', open) or { return [seq] }
		if seq[open + 1..close].contains('|') {
			start, end = open, close
			break
		}
		// A brace group with no choice (`{vex}`) is kept as written.
		from = close + 1
	}
	inner := seq[start + 1..end]
	mut out := []string{}
	for choice in inner.split('|') {
		out << expand_choices(seq[..start] + choice + seq[end + 1..])
	}
	return out
}

// statement_splits returns every way to put `stmts` on lines: each gap is a new line or a space.
fn statement_splits(stmts []string) [][]string {
	if stmts.len <= 1 {
		return [stmts]
	}
	mut out := [][]string{}
	for rest in statement_splits(stmts[1..]) {
		mut joined := [stmts[0] + ' ' + rest[0]]
		joined << rest[1..]
		out << joined
		mut apart := [stmts[0]]
		apart << rest
		out << apart
	}
	return out
}

// disassembly returns the instructions of `objdump -d` output, without padding (`nop` forms),
// each as `bytes mnemonic operands`, so two assemblers or two directive arguments compare.
fn disassembly(output string) []string {
	mut out := []string{}
	mut kept := false
	for line in output.split_into_lines() {
		colon := line.index(':') or { continue }
		addr := line[..colon].trim_space()
		if addr == '' || !addr.bytes().all(it.is_hex_digit()) {
			continue
		}
		words := line[colon + 1..].fields()
		mut k := 0
		for k < words.len && words[k].len == 2 && words[k].bytes().all(it.is_hex_digit()) {
			k++
		}
		if k == 0 {
			continue
		}
		insn := words[k..].join(' ')
		if insn == '' {
			// A continuation line: more bytes of the instruction above, kept only with it.
			if kept && out.len > 0 {
				last := out[out.len - 1]
				fields := last.fields()
				mut nb := 0
				for nb < fields.len && fields[nb].len == 2 && fields[nb].bytes().all(it.is_hex_digit()) {
					nb++
				}
				out[out.len - 1] = (fields[..nb].join(' ') + ' ' + words[..k].join(' ') + ' ' +
					fields[nb..].join(' ')).trim_space()
			}
			continue
		}
		kept = !(insn.contains('nop') || insn.starts_with('data16')
			|| insn.starts_with('xchg %ax,%ax'))
		if !kept {
			continue
		}
		out << words[..k].join(' ') + ' ' + insn
	}
	return out
}

// asm_outcome is what two results are compared by: the bytes, or that the assembler refused (the
// wording of a refusal and the spelling of a disassembly differ between tools).
fn asm_outcome(result string) string {
	if result.starts_with('refuses: ') {
		return 'refuses'
	}
	mut bytes := []string{}
	for insn in result.split(' ; ') {
		for word in insn.fields() {
			if word.len != 2 || !word.bytes().all(it.is_hex_digit()) {
				break
			}
			bytes << word
		}
	}
	return bytes.join(' ')
}

struct AsmRow {
mut:
	group   string
	lines   []string
	checker string
	results map[string]string
}

// cmd_asm runs every split of every sequence through the checker and through every assembler,
// and flags the rows the assemblers treat differently and the choices of a `{a|b}` that change
// what is assembled while the checker's verdict stays the same (or the reverse).
fn cmd_asm(spec Spec) int {
	if spec.assemblers.len < 2 {
		fail('"assemblers" needs every assembler the build may run (GNU as and LLVM\'s at least): rev 111, vlang/v PR 31407')
	}
	if spec.sequences.len == 0 || spec.wrap == '' || spec.check == '' {
		fail('asm needs "sequences", "wrap" (a V file with {template}) and "check" (a command with {file})')
	}
	work := if spec.work != '' {
		spec.work
	} else {
		make_default_work('vprobe_asm')
	}
	os.mkdir_all(work) or { fail('cannot make ${work}: ${err}') }
	mut rows := []AsmRow{}
	for seq in spec.sequences {
		for choice in expand_choices(seq) {
			stmts := choice.split(';').map(it.trim_space()).filter(it != '')
			for j, lines in statement_splits(stmts) {
				rows << AsmRow{
					group: '${seq} #${j}'
					lines: lines
				}
			}
		}
	}
	for i, mut row in rows {
		dir := os.join_path(work, 'r${i + 1}')
		os.mkdir_all(dir) or { fail('cannot make ${dir}: ${err}') }
		os.write_file(os.join_path(dir, 'x.s'), row.lines.map(it.replace('%%', '%')).join('\n') + '\n') or {
			fail('${err}')
		}
		mut template := []string{}
		for k, l in row.lines {
			// Inside a V string literal: escape what V would read (a quote, `\`, `$`).
			lit := l.replace('\\', '\\\\').replace('"', '\\"').replace('$', '\\$')
			template << '\t\t"${lit}' + if k + 1 < row.lines.len { '\\n\\t"' } else { '"' }
		}
		vfile := os.join_path(dir, 'p.v')
		os.write_file(vfile, spec.wrap.replace('{template}', template.join('\n'))) or { fail('${err}') }
		res := exec_one(spec.check.replace('{file}', quoted(vfile)))
		mut verdict := if res.exit_code == 0 { 'accepts' } else { 'refuses' }
		for l in res.output.split_into_lines() {
			if l.contains('error:') || l.contains('warning:') {
				verdict += ': ' + l.all_after('error:').all_after('warning:').trim_space()
				break
			}
		}
		row.checker = verdict
		for a in spec.assemblers {
			r := exec_one('cd ${quoted(dir)} && ${a.cmd}')
			row.results[a.name] = if r.exit_code != 0 {
				mut why := first_line(r.output)
				for l in r.output.split_into_lines() {
					if l.to_lower().contains('error') {
						why = l.trim_space()
						break
					}
				}
				'refuses: ' + why
			} else {
				disassembly(r.output).join(' ; ')
			}
		}
	}
	mut flagged := 0
	println('| # | lines | checker | ' + spec.assemblers.map(it.name).join(' | ') + ' | flag |')
	println('|---|---|---|' + spec.assemblers.map('---').join('|') + '|---|')
	for i, row in rows {
		mut flags := []string{}
		first := asm_outcome(row.results[spec.assemblers[0].name])
		for a in spec.assemblers[1..] {
			if asm_outcome(row.results[a.name]) != first {
				flags << 'assemblers differ'
				break
			}
		}
		for k, other in rows {
			if k == i || other.group != row.group || other.lines == row.lines {
				continue
			}
			for a in spec.assemblers {
				same_code := asm_outcome(other.results[a.name]) == asm_outcome(row.results[a.name])
				if !same_code && other.checker == row.checker {
					flags << 'r${k + 1} assembles differently under ${a.name}, same checker verdict'
				} else if same_code && other.checker != row.checker {
					flags << 'r${k + 1} assembles the same under ${a.name}, other checker verdict'
				}
			}
		}
		if flags.len > 0 {
			flagged++
		}
		cells := spec.assemblers.map(row.results[it.name])
		println('| r${i + 1} | `${row.lines.join('` / `')}` | ${row.checker} | ${cells.join(' | ')} | ${flags.join('; ')} |')
	}
	println('')
	println('${rows.len} rows, ${flagged} flagged. A flagged row gets a disposition: the checker is right for every assembler, a finding, or a limit the docs state (quote it).')
	return if flagged > 0 { 1 } else { 0 }
}

const fault_calls = ['fcntl', 'open', 'fstat']

// fault_shim is the C source of the `LD_PRELOAD` shim of `faults`. The environment says which
// call fails (VPROBE_FAULT_CALL), with which code (VPROBE_FAULT_ERRNO), on which object
// (VPROBE_FAULT_OBJECT, a path whose folder is resolved), and where each failed call is logged
// (VPROBE_FAULT_LOG, one line per hit). A path given to open is made absolute against its folder
// descriptor or the current folder, and its folder resolved, since the file may not exist yet; a
// descriptor is resolved through /proc/self/fd. It holds no single quote: it is a raw V string.
const fault_shim = r'#define _GNU_SOURCE
#include <dlfcn.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

static int wanted(const char *call) {
	const char *c = getenv("VPROBE_FAULT_CALL");
	return c && strcmp(c, call) == 0;
}
static int same_object(const char *full) {
	const char *o = getenv("VPROBE_FAULT_OBJECT");
	return o && full && strcmp(o, full) == 0;
}
static int fd_path(int fd, char *out, size_t size) {
	char link[64];
	snprintf(link, sizeof link, "/proc/self/fd/%d", fd);
	ssize_t k = readlink(link, out, size - 1);
	if (k <= 0) return 0;
	out[k] = 0;
	return 1;
}
static int fd_is_object(int fd) {
	char path[PATH_MAX];
	return fd_path(fd, path, sizeof path) && same_object(path);
}
static int path_is_object(int dir, const char *path) {
	char base[PATH_MAX], full[2 * PATH_MAX + 2], folder[2 * PATH_MAX + 2], real[PATH_MAX];
	char joined[2 * PATH_MAX + 2];
	if (!path || !path[0]) return 0;
	if (path[0] == "/"[0]) {
		snprintf(full, sizeof full, "%s", path);
	} else {
		if (dir == AT_FDCWD) {
			if (!getcwd(base, sizeof base)) return 0;
		} else if (!fd_path(dir, base, sizeof base)) {
			return 0;
		}
		snprintf(full, sizeof full, "%s/%s", base, path);
	}
	char *slash = strrchr(full, "/"[0]);
	size_t n = (size_t)(slash - full);
	memcpy(folder, full, n);
	folder[n] = 0;
	if (!realpath(n ? folder : "/", real)) return 0;
	snprintf(joined, sizeof joined, "%s/%s", strcmp(real, "/") == 0 ? "" : real, slash + 1);
	return same_object(joined);
}
static int fail(const char *what) {
	const char *log = getenv("VPROBE_FAULT_LOG");
	const char *code = getenv("VPROBE_FAULT_ERRNO");
	int e = code ? atoi(code) : EIO;
	if (log) {
		int (*real_open)(const char *, int, ...) = dlsym(RTLD_NEXT, "open");
		int fd = real_open(log, O_WRONLY | O_CREAT | O_APPEND, 0644);
		if (fd >= 0) {
			dprintf(fd, "%s errno=%d pid=%d\n", what, e, (int)getpid());
			close(fd);
		}
	}
	errno = e;
	return -1;
}
static int lock_cmd(int cmd) {
	return cmd == F_SETLK || cmd == F_SETLKW || cmd == F_OFD_SETLK || cmd == F_OFD_SETLKW;
}
static int creates(int flags) {
	return (flags & O_CREAT) || (flags & O_TMPFILE) == O_TMPFILE;
}
#define FCNTL(name) \
int name(int fd, int cmd, ...) { \
	static int (*real)(int, int, ...); \
	if (!real) real = dlsym(RTLD_NEXT, #name); \
	va_list ap; va_start(ap, cmd); void *arg = va_arg(ap, void *); va_end(ap); \
	if (wanted("fcntl") && lock_cmd(cmd) && fd_is_object(fd)) return fail(#name); \
	return real(fd, cmd, arg); \
}
FCNTL(fcntl)
FCNTL(fcntl64)
#define OPEN(name) \
int name(const char *path, int flags, ...) { \
	static int (*real)(const char *, int, ...); \
	if (!real) real = dlsym(RTLD_NEXT, #name); \
	mode_t mode = 0; \
	if (creates(flags)) { va_list ap; va_start(ap, flags); mode = va_arg(ap, int); va_end(ap); } \
	if (wanted("open") && path_is_object(AT_FDCWD, path)) return fail(#name); \
	return real(path, flags, mode); \
}
OPEN(open)
OPEN(open64)
#define OPENAT(name) \
int name(int dir, const char *path, int flags, ...) { \
	static int (*real)(int, const char *, int, ...); \
	if (!real) real = dlsym(RTLD_NEXT, #name); \
	mode_t mode = 0; \
	if (creates(flags)) { va_list ap; va_start(ap, flags); mode = va_arg(ap, int); va_end(ap); } \
	if (wanted("open") && path_is_object(dir, path)) return fail(#name); \
	return real(dir, path, flags, mode); \
}
OPENAT(openat)
OPENAT(openat64)
#define OPEN2(name) \
int name(const char *path, int flags) { \
	static int (*real)(const char *, int); \
	if (!real) real = dlsym(RTLD_NEXT, #name); \
	if (wanted("open") && path_is_object(AT_FDCWD, path)) return fail(#name); \
	return real(path, flags); \
}
OPEN2(__open_2)
OPEN2(__open64_2)
#define OPENAT2(name) \
int name(int dir, const char *path, int flags) { \
	static int (*real)(int, const char *, int); \
	if (!real) real = dlsym(RTLD_NEXT, #name); \
	if (wanted("open") && path_is_object(dir, path)) return fail(#name); \
	return real(dir, path, flags); \
}
OPENAT2(__openat_2)
OPENAT2(__openat64_2)
int fstat(int fd, struct stat *st) {
	static int (*real)(int, struct stat *);
	if (!real) real = dlsym(RTLD_NEXT, "fstat");
	if (wanted("fstat") && fd_is_object(fd)) return fail("fstat");
	return real(fd, st);
}
int fstat64(int fd, struct stat64 *st) {
	static int (*real)(int, struct stat64 *);
	if (!real) real = dlsym(RTLD_NEXT, "fstat64");
	if (wanted("fstat") && fd_is_object(fd)) return fail("fstat64");
	return real(fd, st);
}
'

// FaultRun is one run of `faults`: the calls that failed, the exit code, the paths of the tree
// removed and created by the command, and its output with `{root}` and `{err}` put in.
struct FaultRun {
mut:
	hits    int
	rc      int
	removed []string
	created []string
	output  []string
	skipped string
}

// check_faults stops the run (exit 2) on a faults spec that cannot give a measured row: no base,
// head or cmd, no fault, an unknown call, an object that is not a plain path under the tree,
// no codes, a code outside 1..4095 or given twice, a code under no label or under two, a label
// that names a code `codes` does not hold.
fn check_faults(spec Spec) {
	if spec.base == '' || spec.head == '' || spec.cmd == '' {
		fail('faults needs base, head and cmd')
	}
	if spec.faults.len == 0 {
		fail('faults needs at least one fault: {call, object, codes, meanings}')
	}
	for f in spec.faults {
		if f.call !in fault_calls {
			fail('unknown call `${f.call}`: faults knows ${fault_calls.join(', ')}')
		}
		if f.object == '' || f.object.starts_with('/') || f.object.split('/').any(it == '..') {
			fail('the object `${f.object}` must be a path under the tree, without `..`')
		}
		if f.codes.len == 0 {
			fail('${f.call} ${f.object}: no codes')
		}
		for i, code in f.codes {
			if code < 1 || code > 4095 {
				fail('${f.call} ${f.object}: ${code} is not an error code')
			}
			if code in f.codes[..i] {
				fail('${f.call} ${f.object}: code ${code} is given twice')
			}
			labels := f.meanings.keys().filter(code in f.meanings[it])
			if labels.len != 1 {
				fail('${f.call} ${f.object}: code ${code} must be under exactly one label of `meanings`, it is under ${labels.len}')
			}
		}
		for label, codes in f.meanings {
			for code in codes {
				if code !in f.codes {
					fail('${f.call} ${f.object}: `meanings` ${label} names ${code}, which `codes` does not hold')
				}
			}
		}
	}
}

// meaning_of gives the label of `meanings` that holds `code`; check_faults made it unique.
fn meaning_of(f Fault, code int) string {
	for label, codes in f.meanings {
		if code in codes {
			return label
		}
	}
	return '?'
}

// build_fault_shim writes the shim's source into the work folder and builds it with `cc`, or
// stops the run (exit 2). The library is readable by every account, for root mode. Its path is
// absolute, as the command may change folder, and holds no space or colon: `LD_PRELOAD` splits
// on both and has no escape (ld.so(8)).
fn build_fault_shim(c Ctx) string {
	src := os.abs_path(os.join_path(c.work, 'vprobe_faults.c'))
	so := os.abs_path(os.join_path(c.work, 'vprobe_faults.so'))
	if so.contains(' ') || so.contains(':') {
		fail('the work folder ${c.work} holds a space or a colon, which LD_PRELOAD cannot take: name another `work`')
	}
	os.write_file(src, fault_shim) or { fail('cannot write ${src}: ${err}') }
	res := run_limited('cc -shared -fPIC -O1 -o ${quoted(so)} ${quoted(src)} -ldl')
	if res.exit_code != 0 {
		fail('cannot build the fault shim with cc (exit ${res.exit_code}):\n${res.output}')
	}
	os.chmod(so, 0o755) or { fail('cannot chmod ${so}: ${err}') }
	return so
}

// fault_object gives the path the shim compares with: the object under the fresh tree, `{uid}`
// replaced, its folder resolved as the system resolves it. The folder must exist by then (setup
// made it); one that does not is kept as written, and the row then shows no hit.
fn (c Ctx) fault_object(object string) string {
	uid := if c.root_mode { c.uid } else { os.getuid() }
	full := os.abs_path(os.join_path(c.root, object.replace('{uid}', '${uid}')))
	return os.real_path(os.dir(full)) + '/' + os.base(full)
}

// run_fault runs `cmd` with build `bin` over a fresh tree, with `f.call` failing with `code` on
// `f.object`, or with no fault when `code` is 0. The shim's variables are exported in the
// command's own script only, after `setup`, so neither setup nor the time limit runs with them.
fn (c Ctx) run_fault(bin string, so string, f Fault, code int) FaultRun {
	problem := c.fresh(bin)
	if problem != '' {
		return FaultRun{
			skipped: problem
		}
	}
	log := os.abs_path(os.join_path(c.work, 'fault.log'))
	mut prefix := ''
	if code != 0 {
		os.write_file(log, '') or {
			return FaultRun{
				skipped: 'cannot write ${log}: ${err}'
			}
		}
		c.own(log)
		object := c.fault_object(f.object)
		prefix = 'export LD_PRELOAD=${quoted(so)} VPROBE_FAULT_CALL=${quoted(f.call)} VPROBE_FAULT_ERRNO=${code} VPROBE_FAULT_OBJECT=${quoted(object)} VPROBE_FAULT_LOG=${quoted(log)}\n'
	}
	before := snapshot(c.root)
	res := c.run('user', prefix + c.expand(c.spec.cmd, bin), 'fault')
	after := snapshot(c.root)
	mut r := FaultRun{
		rc:      res.exit_code
		removed: minus(before.keys(), after.keys())
		created: minus(after.keys(), before.keys())
	}
	r.removed.sort()
	r.created.sort()
	if code != 0 {
		r.hits = (os.read_file(log) or { '' }).split_into_lines().filter(it != '').len
	}
	message := if code != 0 { os.posix_get_error_msg(code) } else { '' }
	real_root := os.real_path(c.root)
	for line in res.output.split_into_lines() {
		if line.trim_space() == '' {
			continue
		}
		mut l := line.replace(real_root, '{root}').replace(c.root, '{root}')
		if message != '' {
			l = l.replace(message, '{err}')
		}
		r.output << l
	}
	return r
}

// fault_change says what a run left that its build's control run did not: paths kept that the
// control removed, paths removed that it kept, paths created that it did not create.
fn fault_change(r FaultRun, control FaultRun) string {
	mut parts := []string{}
	keeps := minus(control.removed, r.removed)
	removes := minus(r.removed, control.removed)
	creates := minus(r.created, control.created)
	if keeps.len > 0 {
		parts << 'keeps ${sample(keeps, 4)}'
	}
	if removes.len > 0 {
		parts << 'removes ${sample(removes, 4)}'
	}
	if creates.len > 0 {
		parts << 'creates ${sample(creates, 4)}'
	}
	return if parts.len == 0 { 'as its control' } else { parts.join('; ') }
}

// fault_report is what a row says, for comparing two codes: exit code, paths, output.
fn fault_report(r FaultRun) string {
	return '${r.rc}\x00${r.removed.join('|')}\x00${r.created.join('|')}\x00${r.output.join('\n')}'
}

// fault_cell is one build's cell of a row.
fn fault_cell(build string, r FaultRun, control FaultRun) string {
	if r.skipped != '' {
		return 'NOT RUN: ${r.skipped}'
	}
	if r.hits == 0 {
		if build == 'base' {
			return 'not hit: base never makes this call on the object; exit ${r.rc}, ${fault_change(r, control)}'
		}
		return 'NOT HIT; exit ${r.rc}'
	}
	return '${r.hits} hits, exit ${r.rc}, ${fault_change(r, control)}'
}

fn cmd_faults(spec Spec) int {
	$if !linux {
		fail('faults runs on Linux only: it makes calls fail through LD_PRELOAD. On Windows run it in WSL (wsl -e ...); macOS is not supported.')
	}
	check_faults(spec)
	c := new_ctx(spec)
	so := build_fault_shim(c)
	c.prepare()
	builds := ['base', 'head']
	mut controls := map[string]FaultRun{}
	mut runs := map[string]FaultRun{}
	for build in builds {
		bin := if build == 'base' { spec.base } else { spec.head }
		controls[build] = c.run_fault(bin, so, Fault{}, 0)
		for fi, f in spec.faults {
			for code in f.codes {
				runs['${build}|${fi}|${code}'] = c.run_fault(bin, so, f, code)
			}
		}
	}
	mut rows := 0
	for f in spec.faults {
		rows += f.codes.len
	}
	println('# faults: ${rows} rows, each run with the base build and the head build')
	println('Each row makes one call fail with one code on one object; "hits" counts the calls that failed.')
	println('')
	println('## Control runs (no fault)')
	mut flagged := 0
	mut not_run := 0
	for build in builds {
		r := controls[build]
		if r.skipped != '' {
			println('- ${build}: NOT RUN: ${r.skipped}')
			not_run++
			continue
		}
		println('- ${build}: exit ${r.rc}, removed ${r.removed.len} paths (${sample(r.removed, 6)}), created ${r.created.len} (${sample(r.created, 6)})')
	}
	println('')
	println('## Rows')
	println('| call | object | code | meaning | base | head | verdict |')
	println('|---|---|---|---|---|---|---|')
	mut never_hit := []string{}
	for fi, f in spec.faults {
		for code in f.codes {
			b := runs['base|${fi}|${code}']
			h := runs['head|${fi}|${code}']
			mut verdict := 'same'
			// A head row that ran and was never hit is an error whether or not its base row ran.
			if h.skipped == '' && h.hits == 0 {
				verdict = 'ERROR: the fault was never hit on head; the row measures nothing'
				never_hit << '${f.call} ${f.object} ${code}'
			} else if b.skipped != '' || h.skipped != '' {
				verdict = 'NOT RUN'
				not_run++
			} else if b.rc != h.rc || b.removed != h.removed || b.created != h.created {
				verdict = 'DIFF base and head'
				flagged++
			}
			println('| ${f.call} | ${f.object} | ${code} ${os.posix_get_error_msg(code)} | ${meaning_of(f, code)} | ${fault_cell('base', b, controls['base'])} | ${fault_cell('head', h, controls['head'])} | ${verdict} |')
		}
	}
	println('')
	println('## One report for codes of different meanings')
	println('Codes whose rows end the same (exit code, paths, output after the {err} replacement) on one build. The program cannot tell them apart; when the labels mean different things, one of them is misreported.')
	mut same_reports := 0
	mut outputs := []string{}
	for build in builds {
		for fi, f in spec.faults {
			mut order := []string{}
			mut groups := map[string][]int{}
			for code in f.codes {
				r := runs['${build}|${fi}|${code}']
				if r.skipped != '' || r.hits == 0 {
					continue
				}
				key := fault_report(r)
				if key !in groups {
					order << key
				}
				groups[key] << code
			}
			for key in order {
				codes := groups[key]
				first := runs['${build}|${fi}|${codes[0]}']
				labels := codes.map(meaning_of(f, it))
				mut distinct := []string{}
				for l in labels {
					if l !in distinct {
						distinct << l
					}
				}
				named := codes.map('${it} (${meaning_of(f, it)})').join(', ')
				if distinct.len > 1 {
					println('- FLAG ${build}, ${f.call} ${f.object}: codes ${named} give one report: exit ${first.rc}, ${fault_change(first, controls[build])}')
					same_reports++
				}
				outputs << '### ${build}, ${f.call} ${f.object}: codes ${named}'
				outputs << 'exit ${first.rc}, ${fault_change(first, controls[build])}'
				for line in first.output#[..12] {
					outputs << '    ${line}'
				}
				if first.output.len > 12 {
					outputs << '    ... (+${first.output.len - 12} more lines)'
				}
			}
		}
	}
	if same_reports == 0 {
		println('(none)')
	}
	println('')
	println('## What each report says (codes with one report share it)')
	for line in outputs {
		println(line)
	}
	remove_tree(c.root)
	if never_hit.len > 0 {
		println('')
		println('ERROR: ${never_hit.len} head rows never hit their fault: ${never_hit.join('; ')}.')
		println('The object or the call is wrong, or the program makes the call where the shim cannot see it (a static build, a call inside the C library). These rows are not results.')
		return 2
	}
	return if flagged + same_reports + not_run > 0 { 1 } else { 0 }
}

// stale_note says so when the spec is older than the program it tests: what the program gained
// since the spec was written has no row yet.
fn stale_note(spec_path string, bin string) {
	if bin != '' && os.exists(bin) && os.file_last_mod_unix(spec_path) < os.file_last_mod_unix(bin) {
		println('NOTE: the spec was last changed before the head build was made. Name the rows added for what the head gained since, or say why it needs none.')
		println('')
	}
}

fn main() {
	args := os.args[1..]
	paths := args.filter(!it.starts_with('--'))
	if paths.len != 2
		|| paths[0] !in ['matrix', 'race', 'mutate', 'trace', 'siblings', 'asm', 'faults'] {
		eprintln('usage: v run vprobe.v matrix|race|mutate|trace|siblings|asm|faults <spec.json> [--all] [--list]')
		eprintln('The header of vprobe.v describes the spec.')
		exit(2)
	}
	spec := load_spec(paths[1])
	if paths[0] in ['matrix', 'race', 'faults'] && spec.edits.len == 0 {
		stale_note(paths[1], spec.head)
	}
	code := match paths[0] {
		'matrix' { cmd_matrix(spec, '--all' in args) }
		'race' { cmd_race(spec) }
		'trace' { cmd_trace(spec) }
		'siblings' { cmd_siblings(spec) }
		'asm' { cmd_asm(spec) }
		'faults' { cmd_faults(spec) }
		else { cmd_mutate(spec, '--list' in args, paths[1]) }
	}
	exit(code)
}
