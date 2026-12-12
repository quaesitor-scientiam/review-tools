// Probes for the equivalent rows of the group A survivor follow-up (Windows only).
// trace: for dir `C:\Windows`, pattern = 'C:\Windows\*', FindFirstFileW fills fd.c_file_name with
//   '.', so first == '.', and names[1] == '..'; the root `C:\` gives no '.' or '..' at all.
// controls: must pass: the `C:\Windows` row prints first=`.` second=`..`;
//   must fail: a pipe made with n_length = 0 and b_inherit_handle = false prints inherit=0.
module main

import os

#include <windows.h>

fn C.FindFirstFileW(pattern &u16, data voidptr) voidptr
fn C.FindNextFileW(h voidptr, data voidptr) i32
fn C.FindClose(h voidptr) i32
fn C.CreatePipe(r &voidptr, w &voidptr, sa voidptr, size u32) i32
fn C.GetHandleInformation(h voidptr, flags &u32) i32
fn C.CloseHandle(h voidptr) i32
fn C._wfreopen(path &u16, mode &u16, stream voidptr) voidptr
fn C._wfopen(path &u16, mode &u16) voidptr
fn C.fclose(stream voidptr) i32

struct FindData {
mut:
	attrs       u32
	ctime       [2]u32
	atime       [2]u32
	mtime       [2]u32
	size_high   u32
	size_low    u32
	reserved0   u32
	reserved1   u32
	c_file_name [260]u16
	alt_name    [14]u16
	pad         [8]u8
}

struct SecAttrs {
mut:
	n_length               u32
	lp_security_descriptor voidptr
	b_inherit_handle       i32
}

fn first_names(dir string) []string {
	mut fd := FindData{}
	pattern := (dir.trim_right('\\') + '\\*').to_wide()
	defer { unsafe { free(pattern) } }
	h := C.FindFirstFileW(pattern, voidptr(&fd))
	if h == voidptr(-1) {
		return ['<invalid>']
	}
	mut names := []string{}
	for {
		names << unsafe { string_from_wide(&fd.c_file_name[0]) }
		if names.len == 3 || C.FindNextFileW(h, voidptr(&fd)) == 0 {
			break
		}
	}
	C.FindClose(h)
	return names
}

fn pipe_inherit(n_length u32, inherit i32) u32 {
	sa := SecAttrs{
		n_length:         n_length
		b_inherit_handle: inherit
	}
	mut r := unsafe { nil }
	mut w := unsafe { nil }
	assert C.CreatePipe(&r, &w, voidptr(&sa), 0) != 0
	mut flags := u32(0)
	C.GetHandleInformation(w, &flags)
	C.CloseHandle(r)
	C.CloseHandle(w)
	return flags & 1
}

fn main() {
	tmp := os.join_path(os.vtmp_dir(), 'equiv_probe_${os.getpid()}')
	os.mkdir_all(os.join_path(tmp, 'sub'))!
	os.write_file(os.join_path(tmp, '!first'), '')!
	os.write_file(os.join_path(tmp, '-dash'), '')!
	defer { os.rmdir_all(tmp) or {} }
	for dir in [r'C:\Windows', tmp, os.join_path(tmp, 'sub'), r'S:\repo', r'C:\', r'S:\'] {
		names := first_names(dir)
		println('ls dir=${dir} first=`${names[0]}` second=`${names[1] or { '' }}`')
	}
	println('pipe n_length=24 inherit=1 -> inherit=${pipe_inherit(24, 1)}')
	println('pipe n_length=0  inherit=1 -> inherit=${pipe_inherit(0, 1)}')
	println('pipe n_length=0  inherit=0 -> inherit=${pipe_inherit(0, 0)}')
	// freopen: the stream it returns is the one it was given.
	path := os.join_path(tmp, 'reopen.txt')
	os.write_file(path, 'x')!
	wp := path.to_wide()
	wr := 'r'.to_wide()
	wm := 'w'.to_wide()
	before := C._wfopen(wp, wr)
	got := C._wfreopen(wp, wm, before)
	println('freopen given=${before} returned=${got} same=${before == got}')
	C.fclose(got)
}
