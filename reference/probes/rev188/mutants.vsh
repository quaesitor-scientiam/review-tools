// Plants one wrong version at a time in the state that adversarial round 1 reviewed (vlang commit
// 213f56f0 with reviewed.patch applied) and runs the tests that state
// had for the check.
// trace: `index_of_the_kept_list` replaces `child(&node, index)` by `child(&node, operands.len)` in
//        checker_asm_raw_pressure.v, builds ./vnew, checks both fixtures against their .out and
//        runs checker_asm_raw_test.v; all three pass, so it prints SURVIVED
// The column after it checks `valid`, a block with a skipped operand before its literals, that GCC
// builds (`constant_then_two_equal_literals` in output_sharing.txt).
// controls: `none` must survive and accept `valid`, and `limit_off` (no block is ever
//        reported) must be killed, or the run exits 1, as it does when a planted bug matches no place or
//        does not build
// Usage: v run mutants.vsh <tree>     (a tree with a built ./v; its files are put back after each)
import os

const pressure = 'vlib/v/types/checker_asm_raw_pressure.v'
const call_site = 'vlib/v/types/checker_asm.v'
const fixtures = 'vlib/v/checker/tests/asm_raw_register_pressure_'

struct Mutant {
	name string
	file string
	old  string
	new  string
}

const mutants = [
	Mutant{'none', pressure, 'if need > set.registers.len {', 'if need > set.registers.len {'},
	Mutant{'limit_off', pressure, 'if need > set.registers.len {', 'if need > 1000 {'},
	Mutant{'index_of_the_kept_list', pressure, 'tc.a.child(&node, index)', 'tc.a.child(&node, operands.len)'},
	Mutant{'index_never_advances', pressure, 'child_index++', 'child_index += 0'},
	Mutant{'output_default', pressure, "'+r'\n", "'=r'\n"},
	Mutant{'input_default', pressure, "'r'\n", "''\n"},
	Mutant{'fixed_inout_not_held', pressure, 'if fixed {\n\t\t\t\t\tin_fixed[', 'if fixed {\n\t\t\t\t\tif operand.is_early { in_fixed['},
	Mutant{'one_name_of_the_target', call_site, 'inline_asm_att_arch_bits(header.arch) == 64 {\n\t\ttc.check_inline_asm_raw_register', "header.arch == 'amd64' {\n\t\ttc.check_inline_asm_raw_register"},
	Mutant{'literal_before_fixed', pressure, '} else if fixed {', '} else if fixed && operand.literal == none {'},
	// The two that vprobe plants at the branch of `fixed_inout_not_held`.
	Mutant{'vprobe_drops_the_clause', pressure, 'if operand.is_early || operand.is_inout {', 'if operand.is_early {'},
	Mutant{'vprobe_drops_the_write', pressure, 'if fixed {\n\t\t\t\t\tin_fixed[operand.registers[0]] = true', 'if fixed {\n\t\t\t\t\t'},
]

const valid = 'module main

fn main() {
	asm volatile amd64 raw {
		"nop"
		;
		; "i" (7) "Q" (1) "Q" (2) "Q" (3) "Q" (4) "Q" (4)
	}
}
'

// run_in runs `args` with a limit and gives its result.
fn run_in(args []string) os.Result {
	mut all := ['timeout', '-k', '10', '300']
	all << args
	return os.exec(all)
}

// verdict builds the tree and gives what its tests say.
fn verdict() string {
	build := run_in(['./v', '-o', './vnew', 'cmd/v'])
	if build.exit_code != 0 {
		return 'INVALID: does not build'
	}
	mut killers := []string{}
	for kind in ['err', 'ok'] {
		expected := os.read_file('${fixtures}${kind}.out') or { panic(err) }
		if run_in(['./vnew', '-check', '${fixtures}${kind}.vv']).output.trim_space() != expected.trim_space() {
			killers << '${kind} fixture'
		}
	}
	if run_in(['./vnew', 'test', 'vlib/v/types/checker_asm_raw_test.v']).exit_code != 0 {
		killers << 'checker_asm_raw_test.v'
	}
	return if killers.len == 0 { 'SURVIVED' } else { 'KILLED by ' + killers.join(', ') }
}

if os.args.len != 2 {
	eprintln('usage: v run mutants.vsh <tree>')
	exit(2)
}
os.chdir(os.args[1]) or { panic(err) }
os.setenv('V_C_ERROR_BUG_REPORT_DISABLED', '1', true)
valid_file := os.join_path(os.vtmp_dir(), 'rev188_valid_${os.getpid()}.v')
os.write_file(valid_file, valid) or { panic(err) }
mut broken := false
for m in mutants {
	text := os.read_file(m.file) or { panic(err) }
	if text.count(m.old) != 1 {
		println('${m.name:-26}INVALID: ${text.count(m.old)} places match')
		broken = true
		continue
	}
	mut changed := text.replace(m.old, m.new)
	if m.name == 'fixed_inout_not_held' {
		// Close the added `if` on the same line.
		at := changed.index(m.new) or { panic('gone') }
		end := at + m.new.len + changed[at + m.new.len..].index_u8(`\n`)
		changed = changed[..end] + ' }' + changed[end..]
	}
	os.write_file(m.file, changed) or { panic(err) }
	result := verdict()
	checked := run_in(['./vnew', '-arch', 'amd64', '-check', valid_file])
	accepts := if checked.exit_code == 0 {
		'accepts valid'
	} else if checked.output.contains('needs 5 registers') {
		'REFUSES valid'
	} else {
		'INVALID: ' + checked.output
	}
	os.write_file(m.file, text) or { panic(err) }
	println('${m.name:-26}${result:-36}${accepts}')
	if result.starts_with('INVALID') || accepts.starts_with('INVALID')
		|| (m.name == 'none' && (result != 'SURVIVED' || accepts != 'accepts valid'))
		|| (m.name == 'limit_off' && !result.starts_with('KILLED')) {
		broken = true
		if m.name == 'none' {
			break
		}
	}
}
os.rm(valid_file) or { panic(err) }
if broken {
	eprintln('a control came out wrong, or a mutant was not planted')
	exit(1)
}
