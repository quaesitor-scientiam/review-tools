// Runs the bootstrap route of `v self` of two vlang/v trees with PATH set to one folder at a time:
// the folder of a PowerShell, the same folder through the share \\localhost\C$, and an empty one.
// trace: head, unc-winps -> no compiler at VEXE, so the route starts -> PowerShell is looked up on
//        PATH and started on vc_compat_uint.ps1 -> the line where the run stops is printed
// controls: local-winps must stop at gcc in both trees (PowerShell ran); empty must stop before it
// Usage (Windows only): v vself_share.vsh <base tree> <its compiler> <head tree> <its compiler>
// The share needs an account that may open it. Nothing is written in either tree.
import os

// fail ends the run with exit 2 after a line on stderr.
@[noreturn]
fn fail(why string) {
	eprintln('vself_share: ${why}')
	exit(2)
}

// on_share gives the path of a local folder through the administrative share of its drive.
fn on_share(folder string) string {
	return '\\\\localhost\\' + folder.replace_once(':', '$')
}

if os.user_os() != 'windows' {
	fail('Windows only')
}
if os.args.len != 5 {
	fail('usage: v vself_share.vsh <base tree> <its compiler> <head tree> <its compiler>')
}
winps := os.join_path(os.getenv('SystemRoot'), 'System32', 'WindowsPowerShell', 'v1.0')
pwsh := os.dir(os.find_abs_path_of_executable('pwsh.exe') or { fail('no pwsh.exe on PATH') })
work := os.join_path(os.vtmp_dir(), 'rev180_vself_${os.getpid()}')
old_path := os.getenv('PATH')
trees := [os.abs_path(os.args[1]), os.abs_path(os.args[3])]
compilers := [os.abs_path(os.args[2]), os.abs_path(os.args[4])]
os.setenv('V_C_ERROR_BUG_REPORT_DISABLED', '1', true)
os.setenv('VFLAGS', '', true)
for i, label in ['base', 'head'] {
	root := os.join_path(work, label)
	for folder in [os.join_path(root, 'cmd', 'tools'), os.join_path(root, 'vc'),
		os.join_path(root, 'empty')] {
		os.mkdir_all(folder) or { fail('cannot make ${folder}: ${err}') }
	}
	script := os.join_path('cmd', 'tools', 'vc_compat_uint.ps1')
	os.cp(os.join_path(trees[i], script), os.join_path(root, script)) or { fail(err.msg()) }
	os.write_file(os.join_path(root, 'vc', 'v_win.c'), 'int marker;\n') or { fail(err.msg()) }
	tool := os.join_path(root, 'vself_tool.exe')
	built := os.exec([compilers[i], '-o', tool, os.join_path(trees[i], 'cmd', 'tools', 'vself.v')])
	if built.exit_code != 0 {
		fail(built.output)
	}
	// No compiler is at this path, so the first self-build fails and the bootstrap route starts.
	os.setenv('VEXE', os.join_path(root, 'absent.exe'), true)
	os.chdir(root) or { fail(err.msg()) }
	for name, path in {
		'local-winps': winps
		'empty':       os.join_path(root, 'empty')
		'unc-winps':   on_share(winps)
		'unc-pwsh':    on_share(pwsh)
	} {
		os.setenv('PATH', path, true)
		result := os.exec([tool, 'self', '-o', os.join_path(root, 'replacement.exe')])
		os.setenv('PATH', old_path, true)
		last := result.output.trim_space().split_into_lines().last()
		shown := if last.contains('cmd: ') {
			last.all_before('cmd: ') + 'cmd: ' + last.all_after('cmd: ').all_before(' ') + ' ...'
		} else {
			last
		}
		println('${label} ${name}: exit ${result.exit_code}: ${shown}')
	}
	os.unsetenv('VEXE')
}
os.chdir(os.dir(work)) or {}
os.rmdir_all(work) or { eprintln('vself_share: ${work} stays: ${err}') }
