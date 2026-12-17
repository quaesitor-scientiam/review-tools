// The text round 2 reviewed: one program per shift against base, then bugs planted in it.
// trace: part 1 builds one program per shift with each compiler; part 2 edits the suffix branch of
//        checker_asm.v in the copy, builds nothing, runs the test file (a test compiles the checker
//        it tests), puts the file back and prints which tests failed
// controls: part 1 `nop` must be refused and `xor rbx, rbx` accepted by both; part 2 `unchanged`
//           must pass, `no suffix is 64-bit` must fail
// Usage: v r2_probes.vsh <copy of the text round 2 reviewed> <base tree> <work folder>
//   Both trees have a built ./vnew. The copy is edited while part 2 runs: give it a tree of its own.
// Converted from r2_probes.sh, which made output_round_2_text.txt. Needs timeout (Linux or macOS).
import os

const shifts = ['nop', 'xor rbx, rbx', 'shl [rdi + ptr], 32', 'shl dword ptr [rdi], 32']
const checker = 'vlib/v/types/checker_asm.v'
const test_file = 'vlib/v/types/checker_asm_intel_test.v'
const branch = '\tif name !in inline_asm_intel_shifts && name !in inline_asm_intel_rotates {'

// Planted is one bug: its name, the text it replaces and the text it puts there. `unchanged` has
// neither.
struct Planted {
	name string
	old  string
	new  string
}

const planted = [
	Planted{
		name: 'unchanged'
	},
	Planted{
		name: 'no suffix is 64-bit'
		old:  'return name[name.len - 1] == `q`'
		new:  'return false'
	},
	Planted{
		name: 'the branch open to names that start with sh only'
		old:  branch
		new:  branch.replace('\tif ', "\tif name.starts_with('sh') && ")
	},
	Planted{
		name: 'the rotates clause widened, so that roll does not enter'
		old:  'name !in inline_asm_intel_rotates {'
		new:  'name#[..3] !in inline_asm_intel_rotates {'
	},
]

// fail ends the run with exit 2 after a line on stderr.
@[noreturn]
fn fail(why string) {
	eprintln('r2_probes: ${why}')
	exit(2)
}

// program returns a V program that runs `instruction` between an add on a 16-bit operand and a
// read of the carry flag, with an operand named ptr.
fn program(instruction string) string {
	return 'fn main() {
	mut narrow := u16(1)
	mut ptr := u64(1)
	asm amd64 intel {
		add narrow, 1
		${instruction}
		setc al
		; +r (narrow)
		  +r (ptr)
		; ; rax
	}
	println(narrow)
}
'
}

// verdict builds p.v of `work` to C with ./vnew of `tree`.
fn verdict(tree string, work string) string {
	os.chdir(tree) or { fail('cannot enter ${tree}: ${err}') }
	res := os.exec(['timeout', '-k', '10', '90', './vnew', '-arch', 'amd64', '-o',
		os.join_path(work, 'x.c'), os.join_path(work, 'p.v')])
	if res.exit_code == 0 {
		return 'accepted'
	}
	errors := res.output.split_into_lines().filter(it.contains('error:'))
	return 'refused: ${(errors[0] or { '' }).all_after_last('error: ').limit(90)}'
}

// failed_tests returns the test functions `log` names, each once, in order of name, with a space
// after each.
fn failed_tests(log string) string {
	mut names := []string{}
	for part in log.split('fn test_')[1..] {
		mut n := 0
		for n < part.len && ((part[n] >= `a` && part[n] <= `z`) || part[n] == `_`) {
			n++
		}
		name := 'fn test_${part[..n]} '
		if name !in names {
			names << name
		}
	}
	names.sort()
	return names.join('')
}

// try puts `bug` in the checker of the current folder, whose text is `text`, runs the test file and
// prints the result. The checker holds `text` again when it returns, or the run ends saying that
// it may not.
fn try(bug Planted, text string) {
	edited := if bug.old == '' { text } else { text.replace_once(bug.old, bug.new) }
	defer {
		os.write_file(checker, text) or { fail('cannot put ${checker} back, it may hold a planted bug: ${err}') }
	}
	os.write_file(checker, edited) or {
		println('planted: ${bug.name} | not written: ${err}')
		return
	}
	before, after := text.split('\n'), edited.split('\n')
	mut changed := 0
	for i, line in after {
		if line != before[i] or { '' } {
			changed++
		}
	}
	res := os.exec(['timeout', '-k', '10', '300', './vnew', test_file])
	result := if res.exit_code == 0 { 'passes' } else { 'fails: ${failed_tests(res.output)}' }
	println('planted: ${bug.name} | lines changed ${changed} | test file ${result}')
}

if os.args.len != 4 {
	fail('usage: v r2_probes.vsh <copy of the reviewed text> <base tree> <work folder>')
}
os.find_abs_path_of_executable('timeout') or { fail('timeout is not on PATH') }
reviewed := os.abs_path(os.args[1])
base_tree := os.abs_path(os.args[2])
work := os.abs_path(os.args[3])
for tree in [reviewed, base_tree] {
	if !os.is_executable(os.join_path(tree, 'vnew')) {
		fail('no vnew in ${tree}')
	}
}
os.setenv('V_C_ERROR_BUG_REPORT_DISABLED', '1', true)
os.mkdir_all(work) or { fail('cannot make ${work}: ${err}') }
for shift in shifts {
	os.write_file(os.join_path(work, 'p.v'), program(shift)) or { fail('cannot write p.v: ${err}') }
	on_base := verdict(base_tree, work)
	println('${shift} | base: ${on_base} | text of round 2: ${verdict(reviewed, work)}')
}
os.chdir(reviewed) or { fail('cannot enter ${reviewed}: ${err}') }
text := os.read_file(checker) or { fail('cannot read ${checker}: ${err}') }
for bug in planted {
	try(bug, text)
}
