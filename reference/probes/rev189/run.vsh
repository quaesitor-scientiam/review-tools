// Runs the probes of rev 189: v run run.vsh <base tree> <reviewed tree>
// Both are vlang/v trees with a built ./vnew: d851e2ad81, and 2e91b86e49 on top of it.
// trace: args = [base, reviewed]; each program runs in both trees, the planted bugs in the second only
// controls: every planted bug is undone, and 'control' must pass
import os

const here = @DIR

fn run(tree string, flags string, rest string) string {
	r := os.execute('cd ${tree} && timeout 250 ./vnew ${flags} ${rest} 2>&1')
	return r.output.split_into_lines().map(if it.contains('.cache/') {
		it.all_after_last(': ')
	} else {
		it
	}).join('\n')
}

fn short(out string) string {
	return out.split_into_lines().filter(it.contains('FAIL') || it.contains('Message')
		|| it.contains('> assert') || it.contains('Summary')).map(it.trim_space().all_before(' total.')).join('\n')
}

base, reviewed := os.args[1], os.args[2]
os.setenv('V_C_ERROR_BUG_REPORT_DISABLED', '1', true)
mut out := ''
for name, tree in {
	'base':     base
	'reviewed': reviewed
} {
	for p in ['kept_array.v', 'zero_value.v'] {
		out += '== ${name}, ${p}\n${run(tree, '', 'run ${here}/${p}')}\n'
	}
}
out += '== reviewed, padded_key_left.c.v\n${run(reviewed, '-gc none -d track_heap', 'run ${here}/padded_key_left.c.v')}\n'
for mode in ['', '-gc none', '-autofree'] {
	out += '== reviewed, slice_field.v [${mode}]\n${run(reviewed, mode, 'run ${here}/slice_field.v')}\n'
}
os.write_file('${here}/outputs/programs.txt', out)!

all := 'test vlib/crypto/hmac vlib/crypto/sha256'
one := 'test vlib/crypto/sha256/sha256_free_test.v'
out = '== -autofree, the four new tests\n${short(run(reviewed, '-autofree', 'test vlib/crypto/hmac/hmac_key_wipe_test.c.v vlib/crypto/sha1/sha1_free_test.v vlib/crypto/sha256/sha256_free_test.v vlib/crypto/sha512/sha512_free_test.v'))}\n'
out += '== control, all tests\n${short(run(reviewed, '', all))}\n'
sha := '${reviewed}/vlib/crypto/sha256/sha256.v'
mac := '${reviewed}/vlib/crypto/hmac/hmac.v'
wipe := '\tsubtle.secure_zero(mut d.x)\n'
stop := '\t\$if prealloc {\n\t\treturn\n\t}\n'
plant := fn [reviewed, all, one] (title string, file string, pairs [][]string) string {
	orig := os.read_file(file) or { panic(err) }
	mut t := orig
	for p in pairs {
		if t.count(p[0]) != 1 {
			panic('${title}: ${t.count(p[0])} places')
		}
		t = t.replace(p[0], p[1])
	}
	os.write_file(file, t) or { panic(err) }
	a := short(run(reviewed, '', one))
	b := short(run(reviewed, '', all))
	c := run(reviewed, '', 'run ${here}/kept_array.v').split_into_lines().last()
	os.write_file(file, orig) or { panic(err) }
	return '== ${title}\nsha256_free_test.v alone:\n${a}\nall tests:\n${b}\n${c}\n'
}
out += plant('if d.nx > 0 around the wipe', sha, [[wipe,
	'\tif d.nx > 0 {\n\t\tsubtle.secure_zero(mut d.x)\n\t}\n']])
out += plant('the wipe behind the release', sha, [[wipe, ''],
	['\td.x.free()\n', '\tmut x := unsafe { d.x[..] }\n\td.x.free()\n\tsubtle.secure_zero(mut x)\n']])
out += plant('the wipe behind \$if prealloc { return }', sha, [[wipe, ''], [stop, stop + wipe]])
out += plant('a.data != b.data in place of any_overlap', mac, [
	['!subtle.any_overlap(hashed_key, key)', 'hashed_key.data != key.data'],
	['subtle.any_overlap(digest, unsafe { outer[..] })', 'digest.data == outer.data'],
])
os.write_file('${here}/outputs/tests.txt', out)!
