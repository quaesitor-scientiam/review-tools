// Asks each C compiler, at each optimization level, which operands of an asm block share a register.
// Every block over the registers of `Q`, but the control `four_outputs`, has five or more operands
// for four registers, so it builds only when two of them share one. The `all_15` rows ask the same
// of all 15 general registers; the last two rows run a block that builds and check its result.
// trace: inout_and_fixed_input_same_variable writes t.c with four "+Q" operands a, b, c, d and the
//        input "a" (a), runs `gcc -O2 -w -c t.c`, and prints PASS when that exits 0
// controls: four_outputs must PASS and five_outputs must FAIL in every column, or the run
//        exits 1; with the template `wrong`, which adds twice, the run must say WRONG wherever it builds
// Usage: v run sharing.vsh <compiler> [<compiler> ...]     (amd64 host)
import os

const levels = ['-O0', '-O1', '-O2', '-O3', '-Og', '-Os', '-Oz']

struct Case {
	name   string
	first  string // how the variable `a` starts
	blocks string // the constraints after the template
}

const four = '"+Q"(a), "+Q"(b), "+Q"(c), "+Q"(d)'
const cases = [
	Case{'four_outputs', 'p[0]', '"=Q"(a), "=Q"(b), "=Q"(c), "=Q"(d)'},
	Case{'five_outputs', 'p[0]', '"=Q"(a), "=Q"(b), "=Q"(c), "=Q"(d), "=Q"(e)'},
	Case{'inout_and_fixed_input_same_variable', 'p[0]', '${four} : "a"(a)'},
	Case{'inout_and_fixed_input_other_variable', 'p[0]', '${four} : "a"(e)'},
	Case{'inout_holding_5_and_literal_5', '5', '${four} : "Q"(5ull)'},
	Case{'inout_holding_5_and_int_literal_5', '5', '${four} : "Q"(5)'},
	Case{'inout_holding_5_and_literal_6', '5', '${four} : "Q"(6ull)'},
	Case{'inout_and_literal_both_2_to_the_32', '0x100000000ull', '${four} : "Q"(0x100000000ull)'},
	Case{'inout_2_to_the_32_and_next_literal', '0x100000000ull', '${four} : "Q"(0x100000001ull)'},
	Case{'inout_of_unknown_value_and_literal_5', 'p[0]', '${four} : "Q"(5ull)'},
	Case{'constant_then_two_equal_literals', 'p[0]', ': "i"(7), "Q"(1ull), "Q"(2ull), "Q"(3ull), "Q"(4ull), "Q"(4ull)'},
]

if os.args.len < 2 {
	eprintln('usage: v run sharing.vsh <compiler> [<compiler> ...]')
	exit(2)
}
work := os.join_path(os.vtmp_dir(), 'rev188_sharing_${os.getpid()}')
os.mkdir_all(work) or { panic(err) }
source := os.join_path(work, 't.c')
mut broken := false
for compiler in os.args[1..] {
	println('${compiler}: ${os.exec([compiler, '--version']).output.all_before('\n')}')
	println('${'case':-38}${levels.map('${it:-6}').join('')}')
	for c in cases {
		os.write_file(source, 'typedef unsigned long long u64;
void f(u64 *p) {
	u64 a = ${c.first}, b = p[1], c = p[2], d = p[3], e = p[4];
	__asm__ volatile("nop" : ${c.blocks});
	p[0] = a; p[1] = b; p[2] = c; p[3] = d; p[4] = e;
}
') or {
			panic(err)
		}
		mut row := '${c.name:-38}'
		for level in levels {
			res := os.exec(['timeout', '-k', '5', '60', compiler, level, '-w', '-c', source, '-o',
				os.join_path(work, 't.o')])
			row += '${if res.exit_code == 0 { 'PASS' } else { 'FAIL' }:-6}'
			if (c.name == 'four_outputs' && res.exit_code != 0)
				|| (c.name == 'five_outputs' && res.exit_code == 0) {
				broken = true
			}
		}
		println(row)
	}
	// The same pair with all 15 general registers in use.
	numbers := []int{len: 15, init: index}
	outputs := numbers.map('"+r"(v${it})').join(', ')
	for name, input in {
		'all_15_inouts':                      ''
		'all_15_inouts_and_fixed_input_same': ': "a"(v0)'
	} {
		os.write_file(source, 'long g[16];
void f(void) {
	${numbers.map('long v${it} = g[${it}];').join(' ')}
	__asm__ volatile("nop" : ${outputs} ${input});
	${numbers.map('g[${it}] = v${it};').join(' ')}
}
') or { panic(err) }
		mut row := '${name:-38}'
		for level in levels {
			res := os.exec(['timeout', '-k', '5', '60', compiler, level, '-w', '-c', source, '-o',
				os.join_path(work, 't.o')])
			row += '${if res.exit_code == 0 { 'PASS' } else { 'FAIL' }:-6}'
		}
		println(row)
	}
	// The block adds the fixed input to `b`: 10 + 20 is 30, and the other three values stay.
	for name, template in {
		'same_variable_runs':  'add %4, %1'
		'same_variable_wrong': 'add %4, %1; add %4, %1'
	} {
		os.write_file(source, 'typedef unsigned long long u64;
__attribute__((noinline)) void f(u64 *p) {
	u64 a = p[0], b = p[1], c = p[2], d = p[3];
	__asm__ volatile("${template}" : ${four} : "a"(a) : "cc");
	p[0] = a; p[1] = b; p[2] = c; p[3] = d;
}
int main(void) {
	u64 p[4] = {10, 20, 33, 44};
	f(p);
	return !(p[0] == 10 && p[1] == 30 && p[2] == 33 && p[3] == 44);
}
') or {
			panic(err)
		}
		mut row := '${name:-38}'
		for level in levels {
			program := os.join_path(work, 'run')
			built := os.exec(['timeout', '-k', '5', '60', compiler, level, '-w', source, '-o',
				program])
			said := if built.exit_code != 0 {
				'FAIL'
			} else if os.exec(['timeout', '-k', '5', '10', program]).exit_code == 0 {
				'RIGHT'
			} else {
				'WRONG'
			}
			row += '${said:-6}'
			if name == 'same_variable_wrong' && said == 'RIGHT' {
				broken = true
			}
		}
		println(row)
	}
}
os.rmdir_all(work) or { panic(err) }
if broken {
	eprintln('a control came out wrong')
	exit(1)
}
