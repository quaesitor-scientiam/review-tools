// Runs a makefile line that names a program, with the program's folder on PATH and without it.
// trace: PATH with tools/ -> `step ran`, exit 0; PATH without it -> the line fails, exit 2
// controls: `name on PATH` must print `step ran`; `name not on PATH` must fail
// Usage: v makefile_line.vsh [make program]
import os
import time

// fail ends the run with exit 2 after a line on stderr.
@[noreturn]
fn fail(why string) {
	eprintln('makefile_line: ${why}')
	exit(2)
}

make_name := if os.args.len > 1 { os.args[1] } else { 'make' }
make := os.find_abs_path_of_executable(make_name) or { fail('no ${make_name} on PATH') }
work := os.join_path(os.vtmp_dir(), 'rev180_make_${os.getpid()}')
tools := os.join_path(work, 'tools')
os.mkdir_all(tools) or { fail('cannot make ${tools}: ${err}') }
defer {
	// Windows can hold a program that has just ended for a moment.
	for try in 0 .. 10 {
		os.rmdir_all(work) or {
			if try == 9 {
				eprintln('makefile_line: ${work} stays: ${err}')
			}
			time.sleep(200 * time.millisecond)
			continue
		}
		break
	}
}
source := os.join_path(work, 'step_tool.v')
os.write_file(source, "println('step ran')\n") or { fail('cannot write ${source}: ${err}') }
built := os.exec([@VEXE, '-o', os.join_path(tools, 'step_tool.exe'), source])
if built.exit_code != 0 {
	fail(built.output)
}
makefile := os.join_path(work, 'Makefile')
os.write_file(makefile, 'all:\n\t@step_tool.exe\n') or { fail('cannot write ${makefile}: ${err}') }
old_path := os.getenv('PATH')
for label, path in {
	'name on PATH':     tools + os.path_delimiter + old_path
	'name not on PATH': old_path
} {
	os.setenv('PATH', path, true)
	result := os.exec([make, '-C', work, '--no-print-directory'])
	println('${label}: exit ${result.exit_code}: ${result.output.trim_space().split_into_lines().join(' | ')}')
}
os.setenv('PATH', old_path, true)
