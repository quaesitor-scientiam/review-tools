#!/usr/bin/env -S v

// check_scripts: no script in another language than V, the rule of AGENTS.md. Run by
// .github/workflows/check.yml on every PR; runnable by hand after a commit.
//
// Usage: v hooks/check_scripts.vsh <checkout>
//
// It lists every file of the commit checked out whose name ends in `.sh`, `.ps1`, `.bat` or `.py`,
// in any letter case, but for the two PowerShell hooks AGENTS.md allows. It goes by the name
// alone: a script with another ending, or with none, is not seen. Reads committed content only.
// Exit 0 when there is none, 1 when there is one or git cannot list the files; both are said on
// stdout. A missing or empty argument prints the usage on stderr and exits 1.
import os

const refused = ['.sh', '.ps1', '.bat', '.py']
const allowed = ['hooks/check_powershell_parse.ps1', 'hooks/check_ps1_file_parse.ps1']

// fail prints what does not hold on stdout and ends the run with exit 1.
@[noreturn]
fn fail(why string) {
	println('check_scripts: ${why}')
	exit(1)
}

// committed_files returns the path of every file in the commit checked out in `root`, from the top
// of the repository. It ends the run with exit 1 when git is not on PATH or cannot list them.
fn committed_files(root string) []string {
	git := os.find_abs_path_of_executable('git') or { fail('git is not on PATH') }
	mut p := os.new_process(git)
	p.set_args(['-C', root, 'ls-tree', '-r', '-z', '--full-tree', '--name-only', 'HEAD'])
	p.set_redirect_stdio()
	p.run()
	names := p.stdout_slurp()
	errors := p.stderr_slurp()
	p.wait()
	code := p.code
	p.close()
	if code != 0 {
		fail('cannot list the files of ${root}: ${errors.trim_space()}')
	}
	return names.split('\x00')
}

if os.args.len != 2 || os.args[1] == '' {
	eprintln('check_scripts: usage: check_scripts.vsh <checkout>')
	exit(1)
}
mut found := 0
for file in committed_files(os.args[1]) {
	name := file.to_lower()
	if file !in allowed && refused.any(name.ends_with(it)) {
		println('check_scripts: ${file}: a script here is a V script, name.vsh (AGENTS.md)')
		found++
	}
}
if found > 0 {
	exit(1)
}
