// Tests of `run_limited_windows`, the Windows time limit of vprobe. Run on Windows:
//   v test probes/vprobe_windows_test.v
// The file name ends in `_windows_test.v`, so other systems leave it out. The tests start a copy of
// ping.exe under a name of their own as the program that runs too long, so they can count what is
// left of it by name.
module main

import os
import time

@[typedef]
struct C.JOBOBJECT_EXTENDED_LIMIT_INFORMATION {}

@[typedef]
struct C.JOBOBJECT_BASIC_ACCOUNTING_INFORMATION {}

@[typedef]
struct C.STARTUPINFOW {}

@[typedef]
struct C.PROCESS_INFORMATION {}

@[typedef]
struct C.SECURITY_ATTRIBUTES {}

const sleeper_name = 'vprobe_test_sleeper.exe'
const sleeper = os.join_path(os.vtmp_dir(), sleeper_name)

// sleepers counts the copies of the sleeper that are running.
fn sleepers() int {
	r := os.exec(['tasklist', '/FI', 'IMAGENAME eq ${sleeper_name}', '/NH'])
	return r.output.count(sleeper_name)
}

// sleep_cmd is a command line that runs the sleeper for about `secs` seconds.
fn sleep_cmd(secs int) string {
	return '"${sleeper}" -n ${secs + 1} 127.0.0.1 >nul'
}

fn testsuite_begin() {
	if os.getenv('VPROBE_TEST_PARENT') == '1' {
		// Started by test_the_tree_ends_when_vprobe_dies: hold a long run open until killed.
		run_limited_windows(sleep_cmd(60), 600000)
		exit(0)
	}
	os.exec(['taskkill', '/F', '/IM', sleeper_name])
	os.cp(os.join_path(os.getenv('SystemRoot'), 'System32', 'PING.EXE'), sleeper) or {
		panic('cannot copy ping.exe: ${err}')
	}
}

fn testsuite_end() {
	os.exec(['taskkill', '/F', '/IM', sleeper_name])
	os.rm(sleeper) or {}
}

fn test_the_structs_have_the_c_layout() {
	assert sizeof(JobLimits) == sizeof(C.JOBOBJECT_EXTENDED_LIMIT_INFORMATION)
	assert sizeof(JobAccounting) == sizeof(C.JOBOBJECT_BASIC_ACCOUNTING_INFORMATION)
	assert sizeof(WinStartup) == sizeof(C.STARTUPINFOW)
	assert sizeof(WinProcess) == sizeof(C.PROCESS_INFORMATION)
	assert sizeof(WinSecurity) == sizeof(C.SECURITY_ATTRIBUTES)
}

fn test_kernel32_has_the_job_functions() {
	api := job_api() or {
		assert false, 'kernel32 lacks a job function'
		return
	}
	assert api.query != unsafe { nil }
}

// The expected results are what the deprecated `os.execute` gave for these lines on Windows 11,
// recorded on 2026-12-02.
fn test_a_command_runs_as_os_execute_runs_it() {
	for c, want in {
		'echo hello "quoted world"': os.Result{
			exit_code: 0
			output:    'hello "quoted world"\r\n'
		}
		'cmd /c exit 3':             os.Result{
			exit_code: 3
			output:    ''
		}
		'cmd /c exit 300':           os.Result{
			exit_code: 300
			output:    ''
		}
		'echo out & echo err 1>&2':  os.Result{
			exit_code: 0
			output:    'out \r\nerr \r\n'
		}
		'echo %USERPROFILE%':        os.Result{
			exit_code: 0
			output:    os.getenv('USERPROFILE') + '\r\n'
		}
		'echo ./x':                  os.Result{
			exit_code: 0
			output:    '.\\x\r\n'
		}
	} {
		l := run_limited(c)
		assert l.exit_code == want.exit_code, c
		assert l.output == want.output, c
	}
	// cmd.exe's message is in the system's language, so only its start is fixed.
	l := run_limited('nonexistent_cmd_xyz')
	assert l.exit_code == 1
	assert l.output.starts_with("'nonexistent_cmd_xyz' "), l.output
}

fn test_a_hung_command_ends_with_124_and_its_tree() {
	w := time.new_stopwatch()
	r := run_limited_windows(sleep_cmd(30), 2000)
	assert r.exit_code == 124
	assert w.elapsed().milliseconds() < 6000
	assert r.output.contains('vprobe: ended after 2 s')
	time.sleep(300 * time.millisecond)
	assert sleepers() == 0
}

fn test_the_run_waits_for_what_the_command_left_running() {
	w := time.new_stopwatch()
	r := run_limited_windows('start /b "" ${sleep_cmd(2)} & echo started', 20000)
	assert r.exit_code == 0
	assert r.output.contains('started')
	assert w.elapsed().milliseconds() >= 1500
	assert sleepers() == 0
}

fn test_what_the_command_left_running_is_ended_at_the_limit() {
	w := time.new_stopwatch()
	r := run_limited_windows('start /b "" ${sleep_cmd(30)} & echo started', 2000)
	assert r.exit_code == 124
	assert w.elapsed().milliseconds() < 6000
	time.sleep(300 * time.millisecond)
	assert sleepers() == 0
}

fn test_the_tree_ends_when_vprobe_dies() {
	mut p := os.new_process(os.executable())
	// set_environment replaces the environment, so the parent's is passed on with the marker.
	mut env := os.environ()
	env['VPROBE_TEST_PARENT'] = '1'
	p.set_environment(env)
	p.run()
	mut seen := false
	w := time.new_stopwatch()
	for w.elapsed().milliseconds() < 15000 {
		time.sleep(100 * time.millisecond)
		if sleepers() > 0 {
			seen = true
			break
		}
	}
	assert seen
	p.signal_kill()
	p.wait()
	time.sleep(500 * time.millisecond)
	assert sleepers() == 0
}

fn test_runs_at_once_keep_their_own_output() {
	mut ths := []thread os.Result{}
	for i in 0 .. 3 {
		ths << spawn run_limited_windows('echo copy${i}', 20000)
	}
	rs := ths.wait()
	for i, r in rs {
		assert r.exit_code == 0
		assert r.output.trim_space() == 'copy${i}'
	}
}

// The default work folder is removed while the process is inside it, as `new_ctx` leaves it
// (rev 129): Windows cannot remove the current folder, so `remove_own_work` leaves it first.
fn test_the_default_work_folder_is_removed_from_inside_it() {
	back := os.getwd()
	path := make_default_work('vprobe_wintest')
	os.mkdir(os.join_path(path, 'root')) or { panic(err) }
	os.chdir(path) or { panic(err) }
	remove_own_work()
	left := os.exists(path)
	os.chdir(back) or {}
	assert !left, '${path} was left'
}

// The same with a relative temp folder: from inside the work folder it leads nowhere, so
// `remove_own_work` moves to the folder's own parent instead.
fn test_the_default_work_folder_is_removed_with_a_relative_temp_folder() {
	back := os.getwd()
	old := os.getenv_opt('TMPDIR')
	scratch := os.join_path(os.vtmp_dir(), 'vprobe_reltmp_${os.getpid()}')
	os.mkdir_all(os.join_path(scratch, 'reltmp')) or { panic(err) }
	os.chdir(scratch) or { panic(err) }
	os.setenv('TMPDIR', 'reltmp', true)
	path := make_default_work('vprobe_wintest')
	os.chdir(path) or { panic(err) }
	remove_own_work()
	left := os.exists(path)
	os.chdir(back) or {}
	if v := old {
		os.setenv('TMPDIR', v, true)
	} else {
		os.unsetenv('TMPDIR')
	}
	os.rmdir_all(scratch) or {}
	assert !left, '${path} was left'
}
