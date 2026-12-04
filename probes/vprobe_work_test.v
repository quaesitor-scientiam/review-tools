// Tests of the work folder vprobe makes ready, run on every system: v test probes/vprobe_work_test.v
module main

import os

// A relative `work` is the folder of that name where vprobe was started. `new_ctx` moves into
// it, so `work` and `root` must name it by its full path, or they point one folder down.
fn test_a_relative_work_folder_is_named_by_its_full_path() {
	back := os.getwd()
	scratch := os.join_path(os.vtmp_dir(), 'vprobe_relwork_${os.getpid()}')
	os.mkdir_all(scratch) or { panic(err) }
	os.chdir(scratch) or { panic(err) }
	c := new_ctx(Spec{
		work: 'relw'
	})
	inside := os.real_path(os.getwd())
	// Back out and clean up before any assert.
	os.chdir(back) or {}
	want := os.real_path(os.join_path(scratch, 'relw'))
	os.rmdir_all(scratch) or {}
	assert c.work == want
	assert c.root == os.join_path(want, 'root')
	assert c.template == os.join_path(want, 'template')
	assert inside == want
}
