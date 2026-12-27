// Tests of the mutants `vprobe mutate` generates and of the marker groups of `vprobe siblings`.
// Run: v test probes/vprobe_mutants_test.v
module main

import os

fn test_release_statement_takes_only_a_statement_that_gives_a_resource_back() {
	// The first, a middle and the last name of each list.
	assert release_statement('\tC.FindClose(h_find_files)') or { '' } == 'C.FindClose(h_find_files)'
	assert release_statement('\tC.CloseHandle(pi.h_process)') or { '' } == 'C.CloseHandle(pi.h_process)'
	assert release_statement('\tunsafe { free(wpattern) }') or { '' } == 'unsafe { free(wpattern) }'
	assert release_statement('\tf.close()') or { '' } == 'f.close()'
	assert release_statement('\t\tc.mu.unlock()') or { '' } == 'c.mu.unlock()'
	assert release_statement('\tc.mu.runlock()') or { '' } == 'c.mu.runlock()'
	assert release_statement('\tunsafe { wide.free() }') or { '' } == 'unsafe { wide.free() }'
	// A comment, with and without a space after the slashes.
	assert release_statement('\t// C.FindClose(h)') == none
	assert release_statement('\t//f.close()') == none
	// Not the whole statement: the call's parenthesis closes before the end of the line.
	assert release_statement('\tC.close(fd) == check(1)') == none
	assert release_statement('\tfree(a) + size(b)') == none
	// Not a release: another function whose text only ends like a call.
	assert release_statement('\tclose_all(f)') == none
	// A method call with something around it.
	assert release_statement('\tok := f.close()') == none
	assert release_statement('\treturn f.close()') == none
	assert release_statement('\tif done { f.close() }') == none
	assert release_statement('\tf.close() or { panic(err) }') == none
}

fn test_release_statement_takes_a_one_line_defer_whole() {
	assert release_statement('\tdefer { f.close() }') or { '' } == 'defer { f.close() }'
	assert release_statement('\tdefer { C.CloseHandle(h) }') or { '' } == 'defer { C.CloseHandle(h) }'
	assert release_statement('\tdefer { unsafe { free(wide) } }') or { '' } == 'defer { unsafe { free(wide) } }'
	assert release_statement('\tdefer { unsafe { out.free() } }') or { '' } == 'defer { unsafe { out.free() } }'
	// Not a release, or more than one: the same answers as outside a defer.
	assert release_statement('\tdefer { println(f) }') == none
	assert release_statement('\tdefer { if done { f.close() } }') == none
	assert release_statement('\tdefer { free(a); free(b) }') == none
	assert release_statement('\tdefer { f.close() or { panic(err) } }') == none
	assert release_statement('\t// defer { f.close() }') == none
	// The line that opens a longer block, a line that closes one, and a block with nothing in it.
	assert release_statement('\tdefer { unsafe {') == none
	assert release_statement('\tdefer { unsafe { free(p)') == none
	assert release_statement('\tfree(p) }') == none
	assert release_statement('\tdefer { }') == none
	assert release_statement('\tunsafe { }') == none
}

fn test_release_statement_takes_a_release_whose_error_is_ignored() {
	assert release_statement('\tf.close() or {}') or { '' } == 'f.close() or {}'
	assert release_statement('\tdefer { f.close() or {} }') or { '' } == 'defer { f.close() or {} }'
	assert release_statement('\tunsafe { f.close() or {} }') or { '' } == 'unsafe { f.close() or {} }'
	// An `or` block that does something, or that opens here and goes on: dropping the line would
	// drop the error handling too, or leave its closing brace.
	assert release_statement('\tf.close() or { panic(err) }') == none
	assert release_statement('\tf.close() or { 0 }') == none
	assert release_statement('\tf.close() or {') == none
	// Not a release, or a release with something around it.
	assert release_statement('\tos.rm(path) or {}') == none
	assert release_statement('\tn := f.close() or {}') == none
	assert release_statement('\tif done { f.close() or {} }') == none
	assert release_statement('\t// f.close() or {}') == none
}

fn test_release_statement_takes_a_release_that_passes_its_error_on() {
	assert release_statement('\tf.close()!') or { '' } == 'f.close()!'
	assert release_statement('\tunsafe { f.close()! }') or { '' } == 'unsafe { f.close()! }'
	// Not a release, or a release whose result is used.
	assert release_statement('\tos.rm(path)!') == none
	assert release_statement('\tn := f.close()!') == none
	assert release_statement('\treturn f.close()!') == none
	assert release_statement('\tf.close()!.done()') == none
	assert release_statement('\tassert !f.close()') == none
	assert release_statement('\t// f.close()!') == none
}

fn test_generate_mutants_drops_a_release_whose_error_is_ignored_or_passed_on() {
	releases := gen_from('or_release', 'fn one() {\n\tplain.close() or {}\n\tdefer { deferred.close() or {} }\n\tpassed_on.close()!\n\tkept.close() or { panic(err) }\n}\n',
		['one']).filter(it.note.contains('the release is dropped'))
	assert releases.map('${it.line} ${it.find} -> ${it.replace}') == [
		'2 plain.close() or {} -> ',
		'3 defer { deferred.close() or {} } -> ',
		'4 passed_on.close()! -> ',
	]
}

fn test_generate_mutants_drops_a_release_in_a_defer_of_one_line_or_three() {
	releases := gen_from('defer_release', 'fn one() {\n\tdefer { unsafe { free(one_line) } }\n}\n\nfn three() {\n\tdefer {\n\t\tunsafe { free(three_lines) }\n\t}\n}\n',
		['one', 'three']).filter(it.note.contains('the release is dropped'))
	assert releases.map('${it.line} ${it.find} -> ${it.replace}') == [
		'2 defer { unsafe { free(one_line) } } -> ',
		'7 unsafe { free(three_lines) } -> ',
	]
}

fn test_check_dispositions_reads_each_row_and_checks_what_its_kind_needs() {
	source := tmp_file('disp.v', 'fn f(a bool, b bool) bool {\n\tif a && b {\n\t\treturn true\n\t}\n\treturn a\n}\n')
	first := Mutant{
		file: source
		line: 2
		find: 'a && '
		note: 'f: clause dropped'
	}
	second := Mutant{
		file: source
		line: 2
		find: ' && b'
		note: 'f: clause dropped'
	}
	mut keyed := [first, second]
	assign_mutant_keys(mut keyed)
	k1 := keyed[0].key
	k2 := keyed[1].key
	both := {
		1: keyed[0]
		2: keyed[1]
	}
	check := fn [both] (name string, rows string) int {
		path := tmp_file(name, rows)
		defer {
			os.rm(path) or {}
		}
		return check_dispositions(path, both, '')
	}
	defer {
		os.rm(source) or {}
	}
	// Every row is read, the first and the last; blank lines and `#` lines are skipped.
	assert check('ok.tsv', '# two survivors\n\n1\t${k1}\tlimit\tno test yet\n2\t${k2}\tfinding\ta real gap\n') == 0
	assert check('first_only.tsv', '1\t${k1}\tlimit\tno test yet\n') == 1
	assert check('last_only.tsv', '2\t${k2}\tlimit\tno test yet\n') == 1
	// A row needs an id, a key, a kind and a reason that is not blank. Such a row is one problem,
	// and the survivor it leaves without a disposition is another.
	assert check('no_reason.tsv', '1\t${k1}\tlimit\t \n2\t${k2}\tlimit\tx\n') == 2
	assert check('two_fields.tsv', '1\t${k1}\tlimit\n2\t${k2}\tlimit\tx\n') == 2
	// A row in the old `id<TAB>kind<TAB>reason` form names no mutant, so it is refused.
	assert check('no_key.tsv', '1\tlimit\tno test yet\n2\t${k2}\tlimit\tx\n') == 2
	// An equivalent row quotes code that is in the file, on another line than the mutant's.
	assert check('eq_ok.tsv', '1\t${k1}\tequivalent\tsee `return a`\n2\t${k2}\tlimit\tx\n') == 0
	assert check('eq_same_line.tsv', '1\t${k1}\tequivalent\tsee `if a && b {`\n2\t${k2}\tlimit\tx\n') == 1
	assert check('eq_not_in_file.tsv', '1\t${k1}\tequivalent\tsee `zzz_not_there`\n2\t${k2}\tlimit\tx\n') == 1
	assert check('eq_empty_quote.tsv', '1\t${k1}\tequivalent\tsee `` nothing quoted\n2\t${k2}\tlimit\tx\n') == 1
	// A stated row quotes the sentence that states it, in double quotes.
	assert check('stated_ok.tsv', '1\t${k1}\tstated\tthe PR says "no test yet"\n2\t${k2}\tlimit\tx\n') == 0
	assert check('stated_no_quote.tsv', '1\t${k1}\tstated\tthe PR says so\n2\t${k2}\tlimit\tx\n') == 1
	// When a new mutant kind renumbers the mutants, a row keeps its key: written for mutant 1,
	// it is refused once number 1 is another mutant, and each survivor is then left without one.
	renumbered := {
		1: keyed[1]
		2: keyed[0]
	}
	swapped := tmp_file('swapped.tsv', '1\t${k1}\tlimit\tno test yet\n2\t${k2}\tfinding\ta real gap\n')
	defer {
		os.rm(swapped) or {}
	}
	assert check_dispositions(swapped, renumbered, '') == 4
}

fn test_mutant_keys_name_the_mutant_not_its_place_in_the_list() {
	a := Mutant{
		file: '/x/one.v'
		line: 10
		find: 'a && '
		note: 'f: clause dropped'
	}
	moved := Mutant{
		...a
		line: 14
	}
	other_fn := Mutant{
		...a
		note: 'g: clause dropped'
	}
	other_replace := Mutant{
		...a
		replace: 'true'
	}
	other_file := Mutant{
		...a
		file: '/x/two.v'
	}
	// Each part of the key counts on its own: each mutant is keyed in a list of its own, so the
	// twin count cannot make two keys differ.
	key_of := fn (m Mutant) string {
		mut one := [m]
		assign_mutant_keys(mut one)
		return one[0].key
	}
	assert key_of(other_file) != key_of(a)
	assert key_of(other_fn) != key_of(a)
	assert key_of(other_replace) != key_of(a)
	assert key_of(moved) == key_of(a)
	mut first := [a, other_fn]
	assign_mutant_keys(mut first)
	// The same mutant keeps its key when a mutant is put before it or its line moves.
	mut second := [other_replace, other_fn, moved]
	assign_mutant_keys(mut second)
	assert second[2].key == first[0].key
	assert second[1].key == first[1].key
	assert first[0].key != first[1].key
	assert second[0].key != first[0].key
	// Two mutants that look the same (one text twice in one function) get keys of their own.
	mut twins := [a, moved]
	assign_mutant_keys(mut twins)
	assert twins[0].key != twins[1].key
	assert twins[0].key.len > 0
}

fn test_loop_iterable_wants_a_for_loop_over_a_named_value() {
	assert loop_iterable('\tif name in names {') == none
	assert loop_iterable('\tfor name in  {') == none
}

fn test_loop_iterable_leaves_a_loop_over_a_literal_alone() {
	assert loop_iterable('\tfor name in names {') or { '' } == 'names'
	// The literal starts on the loop's own line: there is no name to slice. This used to panic,
	// which vprobe found when it was run on its own source.
	assert loop_iterable('\t\tfor slice, what in {') == none
	assert loop_iterable('\tfor i in 0 .. n {') == none
}

// tmp_file writes `text` to a file of this test's own and returns its path.
fn tmp_file(name string, text string) string {
	path := os.join_path(os.vtmp_dir(), 'vprobe_test_${os.getpid()}_${name}')
	os.write_file(path, text) or { panic(err) }
	return path
}

fn test_a_dropped_release_can_not_be_filed_as_equivalent() {
	source := tmp_file('held.v', 'fn list() {\n\th := open()\n\tC.FindClose(h)\n\tprintln(h)\n}\n')
	release := Mutant{
		file: source
		line: 3
		find: 'C.FindClose(h)'
		note: 'list: the release is dropped'
	}
	clause := Mutant{
		file: source
		line: 2
		find: 'open()'
		note: 'list: clause dropped'
	}
	mut keyed := [release, clause]
	assign_mutant_keys(mut keyed)
	as_equivalent := tmp_file('eq.tsv', '1\t${keyed[0].key}\tequivalent\tnothing reads it, see `println(h)`\n')
	as_limit := tmp_file('limit.tsv', '1\t${keyed[0].key}\tlimit\tno test counts handles\n')
	clause_equivalent := tmp_file('eq_clause.tsv', '1\t${keyed[1].key}\tequivalent\tnothing reads it, see `println(h)`\n')
	defer {
		os.rm(source) or {}
		os.rm(as_equivalent) or {}
		os.rm(as_limit) or {}
		os.rm(clause_equivalent) or {}
	}
	assert check_dispositions(as_equivalent, {
		1: keyed[0]
	}, '') == 1
	assert check_dispositions(as_limit, {
		1: keyed[0]
	}, '') == 0
	// Another kind of mutant may still be equivalent, when the reason quotes code of the file.
	assert check_dispositions(clause_equivalent, {
		1: keyed[1]
	}, '') == 0
}

fn test_an_equivalent_row_may_cite_a_probe_that_must_print_its_text() {
	source := tmp_file('probe_src.v', 'fn f(a bool) bool {\n\t\$if x64 || x32 {\n\t\treturn a\n\t}\n\treturn false\n}\n')
	clause := Mutant{
		file: source
		line: 2
		find: ' || x32'
		note: 'f: clause dropped'
	}
	release := Mutant{
		file: source
		line: 3
		find: 'free(a)'
		note: 'f: the release is dropped'
	}
	mut keyed := [clause, release]
	assign_mutant_keys(mut keyed)
	k := keyed[0].key
	// The probe runs in the folder it is given: only there is the marker file.
	dir := os.join_path(os.vtmp_dir(), 'vprobe_test_${os.getpid()}_probe_dir')
	os.mkdir_all(dir) or { panic(err) }
	os.write_file(os.join_path(dir, 'probe_marker.txt'), 'marker-of-the-probe-dir\n') or {
		panic(err)
	}
	show := $if windows { 'type probe_marker.txt' } $else { 'cat probe_marker.txt' }
	check := fn [keyed] (name string, reason string, folder string) int {
		path := tmp_file(name, '1\t${keyed[0].key}\tequivalent\t${reason}\n')
		defer {
			os.rm(path) or {}
		}
		return check_dispositions(path, {
			1: keyed[0]
		}, folder)
	}
	defer {
		os.rm(source) or {}
		os.rmdir_all(dir) or {}
	}
	assert k.len > 0
	// The text is printed and the command exits 0: the row holds.
	assert check('probe_ok.tsv', 'no build has x32 alone; probe: echo probe-printed-this => "probe-printed-this"',
		'') == 0
	// The command prints something else, or fails, or the row gives no text: refused.
	assert check('probe_other.tsv', 'probe: echo something-else => "probe-printed-this"', '') == 1
	assert check('probe_exit.tsv', 'probe: exit 3 => "anything"', '') == 1
	assert check('probe_no_text.tsv', 'probe: echo x => ""', '') == 1
	assert check('probe_no_cmd.tsv', 'probe:  => "x"', '') == 1
	// A probe with no command or no text is no probe: the row is read for a quote of the file, as
	// before rev 170, and the quote here holds it.
	assert check('probe_no_cmd_quote.tsv', 'see `return false`; probe:  => "x"', '') == 0
	assert check('probe_no_text_quote.tsv', 'see `return false`; probe: exit 3 => ""', '') == 0
	// It runs in the folder given (the tree), not in the current one.
	assert check('probe_dir.tsv', 'probe: ${show} => "marker-of-the-probe-dir"', dir) == 0
	assert check('probe_wrong_dir.tsv', 'probe: ${show} => "marker-of-the-probe-dir"', '') == 1
	// A dropped release stays refused, probe or not.
	rel := tmp_file('probe_release.tsv', '1\t${keyed[1].key}\tequivalent\tprobe: echo fine => "fine"\n')
	defer {
		os.rm(rel) or {}
	}
	assert check_dispositions(rel, {
		1: keyed[1]
	}, '') == 1
}

fn test_siblings_takes_either_text_of_a_grouped_marker_as_a_site() {
	base := tmp_file('sib_base.v', 'fn look_at_root(p string) bool {\n\treturn is_folder(p)\n}\n\nfn look_at_entry(p string) bool {\n\treturn kind_of(p)\n}\n\nfn other_spelling(p string) string {\n\treturn p\n}\n')
	head := tmp_file('sib_head.v', 'fn look_at_root(p string) bool {\n\treturn is_folder(p)\n}\n\nfn look_at_entry(p string) bool {\n\tq := other_spelling(p)\n\treturn kind_of(q)\n}\n\nfn other_spelling(p string) string {\n\treturn p\n}\n')
	defer {
		os.rm(base) or {}
		os.rm(head) or {}
	}
	// Each text alone marks one site, so there is nothing to compare.
	assert cmd_siblings(Spec{
		source:       head
		changed_from: base
		markers:      ['is_folder(', 'kind_of(']
	}) == 0
	// As one situation, the entry's look gained a call that the root's look lacks.
	assert cmd_siblings(Spec{
		source:       head
		changed_from: base
		markers:      ['is_folder(<or>kind_of(']
	}) == 1
	// An empty alternative marks nothing.
	assert cmd_siblings(Spec{
		source:       head
		changed_from: base
		markers:      ['<or>']
	}) == 0
}

fn test_generate_mutants_drops_each_release_of_a_named_function() {
	path := os.join_path(os.vtmp_dir(), 'vprobe_release_${os.getpid()}.v')
	os.write_file(path, 'fn list(dir string) int {\n\th := open(dir)\n\tn := count(h)\n\tC.FindClose(h)\n\treturn n\n}\n\nfn other() {\n\tf.close()\n}\n')!
	defer {
		os.rm(path) or {}
	}
	mutants := generate_mutants(path, ['list'])
	releases := mutants.filter(it.note.contains('the release is dropped'))
	assert releases.len == 1
	assert releases[0].line == 4
	assert releases[0].find == 'C.FindClose(h)'
	assert releases[0].replace == ''
}

fn test_field_write_takes_only_a_statement_that_stores_in_a_field() {
	assert field_write('\tld.timer_set_at = now') or { '' } == 'ld.timer_set_at = now'
	assert field_write('\t\tc.handshake_ack_received = true') or { '' } == 'c.handshake_ack_received = true'
	assert field_write('\tc.peer_cids[seq] = next.clone()') or { '' } == 'c.peer_cids[seq] = next.clone()'
	// Not a field: a local name, a declaration, a comparison, a compound operator.
	assert field_write('\tx = 1') == none
	assert field_write('\tx := a.b') == none
	assert field_write('\tif a.b == c {') == none
	assert field_write('\ta.b += 1') == none
	assert field_write('\tok := a.b != c') == none
	// Something besides a name before the ` = `, at its start, middle and end.
	assert field_write('\t*a.b = x') == none
	assert field_write('\tunsafe { a.b = x }') == none
	assert field_write('\ta.b() = x') == none
	// A comment, and a value that goes on to a further line.
	assert field_write('\t// c.x = 1') == none
	assert field_write('\tc.state = Foo{') == none
	assert field_write('\tc.x = compute(a,') == none
	assert field_write('\tc.x = match y {') == none
}

fn test_generate_mutants_drops_each_field_write_of_a_named_function() {
	path := os.join_path(os.vtmp_dir(), 'vprobe_field_${os.getpid()}.v')
	os.write_file(path, 'fn ack(mut c Conn, now u64) {\n\tc.acked = true\n\tn := c.count\n\tc.at = now\n}\n\nfn other(mut c Conn) {\n\tc.acked = false\n}\n')!
	defer {
		os.rm(path) or {}
	}
	writes := generate_mutants(path, ['ack']).filter(it.note.contains('the field write is dropped'))
	assert writes.map(it.line) == [2, 4]
	assert writes.map(it.find) == ['c.acked = true', 'c.at = now']
	assert writes.all(it.replace == '')
}

fn test_literal_field_takes_only_a_whole_field_line_of_a_literal() {
	assert literal_field('\t\tcopy: copy_of(s.file, roots)') or { '' } == 'copy: copy_of(s.file, roots)'
	assert literal_field('\t\tmod:  s.parent') or { '' } == 'mod:  s.parent'
	assert literal_field("\t\tnote: 'a: b'") or { '' } == "note: 'a: b'"
	assert literal_field('\t\t_x1: 1') or { '' } == '_x1: 1'
	// A label, a value that goes on to a further line, a key that is no name.
	assert literal_field('\touter: for x in xs {') == none
	assert literal_field('\t\tstate: Foo{') == none
	assert literal_field('\t\tids:   ids.filter(f(a,') == none
	assert literal_field("\t\tnote: 'a string that goes on") == none
	assert literal_field('\t\tid: 1,') == none
	assert literal_field("\t\t'a': 1") == none
	assert literal_field('\t\ta.b: 1') == none
	assert literal_field('\t\t1: x') == none
	assert literal_field(': x') == none
	assert literal_field("\tprintln('x: y')") == none
	// A section of a struct declaration, a comment, a declaration.
	assert literal_field('pub mut:') == none
	assert literal_field('\t// copy: copy_of(f)') == none
	assert literal_field('\tx := a') == none
}

fn test_generate_mutants_leaves_each_literal_field_of_a_named_function_out() {
	path := os.join_path(os.vtmp_dir(), 'vprobe_litfield_${os.getpid()}.v')
	os.write_file(path, 'fn add(mut out []Cand, s Sym) {\n\tout << Cand{\n\t\tid:   s.id\n\t\tcopy: copy_of(s.file)\n\t}\n}\n\nfn other() Cand {\n\treturn Cand{\n\t\tid: 1\n\t}\n}\n')!
	defer {
		os.rm(path) or {}
	}
	fields := generate_mutants(path, ['add']).filter(it.note.contains('the field is left out of the literal'))
	assert fields.map(it.line) == [3, 4]
	assert fields.map(it.find) == ['id:   s.id', 'copy: copy_of(s.file)']
	assert fields.all(it.replace == '')
}

fn test_generate_mutants_forces_each_guard_of_a_named_function_to_fire() {
	path := os.join_path(os.vtmp_dir(), 'vprobe_always_${os.getpid()}.v')
	os.write_file(path, 'fn sent(mut c Conn, in_flight bool, now u64) {\n\tif in_flight {\n\t\tc.at = now\n\t}\n\tif c.n > 0 && c.open {\n\t\treturn\n\t}\n\tif x := c.next {\n\t\tc.at = x\n\t}\n\tif c.v is Foo {\n\t\tc.at = 1\n\t}\n\tif true {\n\t\tc.at = 2\n\t}\n\tfor v in c.items {\n\t\tc.at = v\n\t}\n\tif c.n == 0 { return }\n}\n\nfn other(mut c Conn, b bool) {\n\tif b {\n\t\tc.at = 0\n\t}\n}\n')!
	defer {
		os.rm(path) or {}
	}
	always := generate_mutants(path, ['sent']).filter(it.note.contains('guard always fires'))
	assert always.map(it.line) == [2, 5]
	assert always.map(it.find) == ['if in_flight {', 'if c.n > 0 && c.open {']
	assert always.all(it.replace == 'if true {')
}

fn test_clause_drops_reaches_a_group_inside_a_clause() {
	assert clause_drops('	return a && b') == ['a && ', ' && b']
	// Each clause of a group, as well as the group itself.
	assert clause_drops("	return c && (d || (x['a'] && x['b']))") == ['c && ',
		" && (d || (x['a'] && x['b']))", 'd || ', " || (x['a'] && x['b'])", "x['a'] && ", " && x['b']"]
	assert clause_drops('	&& (!p.has || (q && r))') == ['&& (!p.has || (q && r))', '!p.has || ',
		' || (q && r)', 'q && ', ' && r']
	assert clause_drops('	if list.any(it.a && it.b) {') == ['it.a && ', ' && it.b']
	// Two groups on one line.
	assert clause_drops('	if (a && b) || (c && d) {') == ['(a && b) || ', ' || (c && d)', 'a && ',
		' && b', 'c && ', ' && d']
	// A group that the line does not close, and one inside a string, give nothing.
	assert clause_drops('	if a && (b || c') == ['a && ', ' && (b || c']
	assert clause_drops("	x := f('(a && b)')") == []
}

fn test_clause_drops_of_an_inline_if_stays_in_its_condition() {
	assert clause_drops('	x := if a && b { c } else { d }') == ['a && ', ' && b']
	assert clause_drops('	x = if a || f(b) { c && d } else { e }') == ['a || ', ' || f(b)']
	assert clause_drops('	if a && b { return c }') == ['a && ', ' && b']
	assert clause_drops('	x := a && b') == ['a && ', ' && b']
	assert clause_drops("	x := if a == ' {' && b { c } else { d }") == [
		"a == ' {' && ",
		' && b',
	]
	assert clause_drops('	x := if a[f(1 {)] && b { c }') == ['a[f(1 {)] && ', ' && b']
}

// A drop of a compile-time condition keeps its `$if`, and one of `return if` keeps the `if` and
// both branches (vlang/v `vlib/os/file.c.v` and vprobe.v's own exit code, 2026-12-12: the drops
// took the keyword and did not compile).
fn test_clause_drops_keep_the_if_of_a_comptime_or_returned_condition() {
	line := '	\$if a || b {'
	assert clause_drops(line) == ['a || ', ' || b']
	assert clause_drops(line).map(line.replace_once(it, '')) == ['	\$if b {', '	\$if a {']
	assert clause_drops('	\$if !freestanding && !syscalls {') == [
		'!freestanding && ',
		' && !syscalls',
	]
	assert clause_drops('	\$if a && b && c {') == ['a && ', ' && b', ' && c']
	assert clause_drops('	\$if a || b { x = 1 }') == ['a || ', ' || b']
	assert clause_drops('	} \$else \$if a || b {') == ['a || ', ' || b']
	assert clause_drops('	x := \$if a && b { 1 } \$else { 2 }') == ['a && ', ' && b']
	assert clause_drops('	return \$if a || b { 1 } \$else { 2 }') == ['a || ', ' || b']
	assert clause_drops('	return if a || b || c { 1 } else { 0 }') == ['a || ', ' || b', ' || c']
	assert clause_drops('	return if a && b { 1 } else { 0 }') == ['a && ', ' && b']
}

fn test_clause_drops_lines_quotes_and_more_than_two_clauses() {
	assert clause_drops('') == []
	assert clause_drops('	// if a && b {') == []
	assert clause_drops('	|| a || b {') == ['|| a ', ' || b']
	// A continuation line is not searched for an assignment: its ` = ` is in a string.
	assert clause_drops("	|| s == 'a = b' && t") == ["|| s == 'a = b' ", ' && t']
	assert clause_drops('	if a && b && c {') == ['a && ', ' && b', ' && c']
	assert clause_drops('	return (a && b && c)') == ['a && ', ' && b', ' && c']
	// An escaped quote does not end a string, at the top, in a group and before a block.
	assert clause_drops("	return a == '\\' && b' && c") == ["a == '\\' && b' && ", ' && c']
	assert clause_drops("	return f(a == '\\' && b' && c)") == ["a == '\\' && b' && ", ' && c']
	assert clause_drops("	x := if a == '\\' {' && b { c }") == ["a == '\\' {' && ", ' && b']
	assert clause_drops("	x := if a == 'x {' && b { c }") == ["a == 'x {' && ", ' && b']
	// A brace with no space before it is a literal, and a line may end in a blank.
	assert clause_drops('	x := if a == Foo{} && b { c }') == ['a == Foo{} && ', ' && b']
	assert clause_drops('	x := if a && b ') == ['a && ', ' && b ']
	// The braces of `unsafe` and `or` are not the block, with the block on the line or not.
	assert clause_drops('	if a == unsafe { nil } && b') == [
		'a == unsafe { nil } && ',
		' && b',
	]
	assert clause_drops('	if a == unsafe { nil } && b { return }') == [
		'a == unsafe { nil } && ',
		' && b',
	]
	assert clause_drops('	x := if m[k] or { [1] } == c && b { d }') == [
		'm[k] or { [1] } == c && ',
		' && b',
	]
	assert clause_drops('	if !unsafe { f(g or { h }) } && b { c && d }') == [
		'!unsafe { f(g or { h }) } && ',
		' && b',
	]
	assert clause_drops('	if m or { if p { q } else { r } } && b { c && d }') == [
		'm or { if p { q } else { r } } && ',
		' && b',
	]
	assert clause_drops('	if Foo{} == m or { if p { q } else { r } } && b { c }') == [
		'Foo{} == m or { if p { q } else { r } } && ',
		' && b',
	]
	assert clause_drops('	if a || vor { b && c }') == ['a || ', ' || vor']
	// A bracket that the line did not open.
	assert clause_drops('	a) && b {') == []
}

fn test_scanners_read_on_after_a_string_that_ends_in_a_backslash() {
	// The same condition with an ordinary string: its clauses are found in each place.
	for lit in ["'x'", "'\\\\'"] {
		assert clause_drops('\treturn s == ${lit} && b') == ['s == ${lit} && ', ' && b'], lit
		assert clause_drops('\tx := if s == ${lit} && b { 1 } else { 2 }') == [
			's == ${lit} && ',
			' && b',
		], lit
		assert clause_drops('\treturn (s == ${lit} && b)') == ['s == ${lit} && ', ' && b'], lit
		assert matching_paren('f(${lit}, b) + c', 1) == 'f(${lit}, b)'.len - 1, lit
		assert top_level_comparison('f(${lit}) == b'), lit
	}
	assert top_level_comparison("f('\\'') == b")
}

fn test_literal_field_takes_a_value_that_holds_an_escaped_quote() {
	for value in ["'x'", "'\\''", "'\\\\'", '`\\``', "f('\\'', b)"] {
		assert literal_field('\tsep: ${value}') or { 'none' } == 'sep: ${value}', value
	}
	// A bracket in the text is no bracket, and a value that goes on is still left alone.
	assert literal_field("\tsep: '\\'('")? == "sep: '\\'('"
	assert literal_field("\tsep: f('\\'',") == none
}

fn test_guard_with_clauses_in_a_group_only_keeps_its_never_fires_mutant() {
	path := os.join_path(os.temp_dir(), 'vprobe_guard_${os.getpid()}.v')
	os.write_file(path, 'fn f(x []Foo) bool {\n\tif x.any(it.a && it.b) {\n\t\treturn true\n\t}\n\tif g || h {\n\t\treturn true\n\t}\n\treturn false\n}\n')!
	defer {
		os.rm(path) or {}
	}
	found := generate_mutants(path, ['f']).map('${it.line} ${it.find} -> ${it.replace}')
	assert '2 if x.any(it.a && it.b) { -> if false {' in found
	assert '2 it.a &&  -> ' in found
	// A guard with clauses of its own has a mutant per clause instead.
	assert '5 if g || h { -> if false {' !in found
	assert '5 g ||  -> ' in found
	assert '5  || h -> ' in found
}

fn test_clause_drops_of_a_group_end_at_its_commas() {
	// A comma after the clauses, before them, on both sides, and between two conditions.
	assert clause_drops('	return true in [a && b, c]') == ['a && ', ' && b']
	assert clause_drops('	return f(x, a && b)') == ['a && ', ' && b']
	assert clause_drops('	return f(x, a && b && c, d)') == ['a && ', ' && b', ' && c']
	assert clause_drops('	return both(a && b, c || d)') == ['a && ', ' && b', 'c || ', ' || d']
	// A comma of an inner group or of a string ends no clause of the outer one.
	assert clause_drops('	return (f(x, y) && b)') == ['f(x, y) && ', ' && b']
	assert clause_drops("	return (a == 'x, y' && b)") == ["a == 'x, y' && ", ' && b']
	assert clause_drops('	return f(g(x, a && b), c || d)') == ['c || ', ' || d', 'a && ', ' && b']
	// The label of a named argument is no part of the clause.
	assert clause_drops('	return f(x, ok: a && b, c: d)') == ['a && ', ' && b']
	assert clause_drops("	return ('a: b' in c && d)") == ["'a: b' in c && ", ' && d']
	assert clause_drops('	return ("a: b" in c && d)') == ['"a: b" in c && ', ' && d']
	assert clause_drops('	return (`:`  in c && d)') == ['`:`  in c && ', ' && d']
	assert clause_drops('	x := f(|a && b)') == []
	assert clause_drops("	return (a.b(': c: ') || d)") == ["a.b(': c: ') || ", ' || d']
	assert clause_drops('	return f(is_1: a && b)') == ['a && ', ' && b']
	// A part that is one word, or that has no block after its `if`.
	assert clause_drops("	x := f('a:', if, (a && b))") == ['a && ', ' && b']
	assert clause_drops('	x := f(a:) && (c || d)') == ['f(a:) && ', ' && (c || d)', 'c || ',
		' || d']
	assert clause_drops('	x := f(g:, (if a && b), c)') == ['a && ', ' && b']
	assert clause_drops('	return f(a == Kind.b && c)') == ['a == Kind.b && ', ' && c']
}

fn test_clause_drops_of_a_group_leave_braces_whole() {
	// The body of a function literal is not part of the group's condition.
	assert clause_drops('	if list.any(fn (x int) bool { return x && y }) && b {') == [
		'list.any(fn (x int) bool { return x && y }) && ',
		' && b',
	]
	assert clause_drops('	x := f(fn (x int) bool { return (x && y) })') == ['x && ', ' && y']
	assert clause_drops('	x := f(m or { a, b && c }, d || e)') == ['d || ', ' || e']
	assert clause_drops('	x := (a && m or { b || c })') == ['a && ', ' && m or { b || c }']
	// The parameters of a lambda and the block of an `if` are no part of the clause.
	assert clause_drops('	return list.any(|x| x && y)') == ['x && ', ' && y']
	assert clause_drops('	return list.any(z, |x, w| x && w)') == ['x && ', ' && w']
	assert clause_drops('	return f(|| x && y)') == ['x && ', ' && y']
	assert clause_drops('	return f(a | b && c)') == ['a | b && ', ' && c']
	assert clause_drops('	x := f(match a && b { c || d { e } else { g } })') == [
		'a && ',
		' && b',
	]
	assert clause_drops('	x := f(ok: if a && b { c } else { d })') == ['a && ', ' && b']
	assert clause_drops('	x := f(if a { b } else { c && d }, (e && g))') == ['e && ', ' && g']
	assert clause_drops('	x := f(if a && b { c && d } else if p && q { r } else { e }, g || h)') == [
		'a && ',
		' && b',
		'g || ',
		' || h',
	]
}

fn test_changed_constant_mutants_halve_and_double_each_new_integer_constant() {
	base := tmp_file('const_base.v', 'const a = 10\nconst b = 3600\nconst (\n\tc = 8\n\td = 5\n)\nfn f() {\n\tx := 4\n}\n')
	head := tmp_file('const_head.v', "const a = 10\nconst b = 7200\nconst (\n\tc = 8\n\td = 6 // six\n\te = 1\n\tz = 0\n)\nconst s = 'x'\nconst t = 2 * time.second\nconst u = 1_000\npub const w = 40\nconst y = i64(5)\nfn f() {\n\tx = 9\n\tconst_like := 3\n\tconst (\n\t\tq = 7\n\t)\n}\nconst big = 9999999999999999999\n")
	defer {
		os.rm(base) or {}
		os.rm(head) or {}
	}
	got := changed_constant_mutants(base, head).map('${it.line}|${it.find}|${it.replace}|${it.note}')
	assert got == [
		'2|= 7200|= 3600|const b: the value halved',
		'2|= 7200|= 14400|const b: the value doubled',
		'5|= 6|= 3|const d: the value halved',
		'5|= 6|= 12|const d: the value doubled',
		'6|= 1|= 0|const e: the value halved',
		'6|= 1|= 2|const e: the value doubled',
		'11|= 1_000|= 500|const u: the value halved',
		'11|= 1_000|= 2000|const u: the value doubled',
		'12|= 40|= 20|const w: the value halved',
		'12|= 40|= 80|const w: the value doubled',
		'13|= i64(5)|= i64(2)|const y: the value halved',
		'13|= i64(5)|= i64(10)|const y: the value doubled',
	]
	// What gets no planted bug is named, so the pass fills those rows by hand (rev 163).
	assert changed_constants_skipped(base, head) == ['z', 's', 't', 'big']
	// A new file: every integer constant is new.
	empty := tmp_file('const_empty.v', '')
	defer {
		os.rm(empty) or {}
	}
	assert changed_constant_mutants(empty, base).map(it.line) == [1, 1, 2, 2, 4, 4, 5, 5]
}

fn test_changed_constant_mutants_read_a_cast_and_an_integer_expression() {
	// Missed on vlang/v PR 28164's h3 client fixes (adversarial round of 2026-12-06): the value
	// `u64(1024 * 1024)` got no planted bug and the run printed "none" (rev 163).
	base := tmp_file('cexpr_base.v', '')
	head := tmp_file('cexpr_head.v', "const a = u64(1024 * 1024)\nconst b = 1 << 20\nconst c = u8(200)\nconst d = 0x105\nconst e = 2 * time.second\nconst f = 10 + 6 - 2 * 3\nconst g = 1 << 63\nconst h = -4\nconst s = 'x'\nconst z = 0\nconst k = f32(2)\nconst m = u16(0x1_00)\n")
	defer {
		os.rm(base) or {}
		os.rm(head) or {}
	}
	got := changed_constant_mutants(base, head).map('${it.line}|${it.find}|${it.replace}')
	assert got == [
		'1|= u64(1024 * 1024)|= u64(524288)',
		'1|= u64(1024 * 1024)|= u64(2097152)',
		'2|= 1 << 20|= 524288',
		'2|= 1 << 20|= 2097152',
		// Doubled, 400 does not fit in a u8: no planted bug that cannot compile.
		'3|= u8(200)|= u8(100)',
		'4|= 0x105|= 130',
		'4|= 0x105|= 522',
		// `*` binds tighter than `+` and `-`: 10 + 6 - 6.
		'6|= 10 + 6 - 2 * 3|= 5',
		'6|= 10 + 6 - 2 * 3|= 20',
		'12|= u16(0x1_00)|= u16(128)',
		'12|= u16(0x1_00)|= u16(512)',
	]
	assert changed_constants_skipped(base, head) == ['e', 'g', 'h', 's', 'z', 'k']
}

fn test_generate_mutants_tries_a_state_check_in_each_other_state() {
	// Missed on vlang/v PR 28164's h3 client fixes (adversarial round of 2026-12-06):
	// `r.mode == .frame_header` passed every test as `r.mode != .data_payload` (rev 163).
	// A one-line enum and a struct's fields are no members; a comment or an attribute in an
	// enum adds none; a member may hold `_`; `pub enum` counts.
	path := tmp_file('states.v', 'enum One { z }\nstruct S {\n\ta int\n\tq int\n}\nenum Two {\n\tx\n\ty\n}\npub enum Mode {\n\ta\n\t// a comment\n\tb_x = 4\n\t@[deprecated]\n\tc\n}\n\nenum Other {\n\tp\n\tq\n\tc\n}\n\nfn f(m Mode, t Two) bool {\n\tif m == .a && t == .x {\n\t\treturn true\n\t}\n\t// m == .b_x\n\treturn m != .c || r.mode != .b_x || m == .a\n}\n')
	defer {
		os.rm(path) or {}
	}
	ms := generate_mutants(path, ['f']).filter(it.note.contains(': state check '))
	assert ms.all(it.file == path)
	// Two has two members: its other state is the guard forced on or off, already planted.
	// `.c` is a member of two enums of the file: which one `m` is cannot be read from the text.
	// On one line, `==` comes before `!=`.
	assert ms.map('${it.line}|${it.find}|${it.replace}') == [
		'25|m == .a|m != .b_x',
		'25|m == .a|m != .c',
		'29|m == .a|m != .b_x',
		'29|m == .a|m != .c',
		'29|r.mode != .b_x|r.mode == .a',
		'29|r.mode != .b_x|r.mode == .c',
	]
	states := {
		'a': ['a', 'b', 'c']
		'b': ['a', 'b', 'c']
	}
	// At the start of the line; with nothing on the left; twice on one line.
	assert state_check_mutants(path, 1, 'm == .a', 'f', states).map(it.replace) == [
		'm != .b',
		'm != .c',
	]
	assert state_check_mutants(path, 1, '\tg( == .a)', 'f', states).len == 0
	assert state_check_mutants(path, 1, '\tif m == .a || m == .a {', 'f', states).len == 0
}

// civ is const_int_value's value, or -1 when it reads none.
fn civ(raw string) i64 {
	value, _ := const_int_value(raw) or { return -1 }
	return value
}

fn test_const_int_value_refuses_what_it_cannot_read_exactly() {
	// No space around `<<`; one `<` is a comparison, not a shift.
	assert civ('2<<3') == 16
	assert civ('1 < 2') == -1
	assert civ('1 <') == -1
	// An operator with no literal after it.
	assert civ('3 *') == -1
	// 0 times anything is 0, with no division by zero on the way.
	assert civ('0 * 4') == 0
	// Bits shifted past the top, a sum that wraps back to a positive value, and a negative result.
	assert civ('17 << 60') == -1
	assert civ('0x7ffffffffffffffe + 0x7ffffffffffffffe + 10') == -1
	assert civ('2 - 5') == -1
	// A value whose double passes the i64 maximum is halved only.
	base := tmp_file('chuge_base.v', '')
	head := tmp_file('chuge_head.v', 'const huge = 0x4000000000000001\n')
	defer {
		os.rm(base) or {}
		os.rm(head) or {}
	}
	assert changed_constant_mutants(base, head).map(it.replace) == ['= 2305843009213693952']
}

fn test_generate_mutants_cuts_and_reverses_each_loop_of_a_named_function() {
	path := os.join_path(os.vtmp_dir(), 'vprobe_loops_${os.getpid()}.v')
	os.write_file(path, "fn take(groups []string) string {\n\tmut out := ''\n\tfor line in groups[0].split_into_lines() {\n\t\tout += line\n\t}\n\treturn out\n}\n")!
	defer {
		os.rm(path) or {}
	}
	loops := generate_mutants(path, ['take']).filter(it.note.contains(': the loop sees '))
	assert loops.map(it.line) == [3, 3, 3]
	assert loops.all(it.find == ' in groups[0].split_into_lines() {')
	assert loops.map(it.replace) == [' in groups[0].split_into_lines()#[..1] {',
		' in groups[0].split_into_lines()#[-1..] {', ' in groups[0].split_into_lines().reverse() {']
	// The order of the items matters to a loop that writes them out: a test that sees one item,
	// or items that are all alike, passes with the order reversed (vlang/v PR 33063, round 3).
	assert loops[2].note.ends_with(': the loop sees the items in reverse order')
}

fn test_generate_mutants_stops_a_loop_with_skips_after_its_first_full_pass() {
	path := os.join_path(os.vtmp_dir(), 'vprobe_stop_${os.getpid()}.v')
	os.write_file(path, "fn take(mut groups []string) {\n\tfor i, group in groups {\n\t\tif group == '' {\n\t\t\tcontinue\n\t\t}\n\t\tgroups[i] = group.trim_space()\n\t}\n\tfor g in groups {\n\t\tprintln(g)\n\t}\n}\n")!
	defer {
		os.rm(path) or {}
	}
	// Only the loop with a skip gets the mutant: without one it is the first-item cut again.
	stops := generate_mutants(path, ['take']).filter(it.note.contains('after the first item'))
	assert stops.map(it.line) == [7]
	assert stops.map(it.find) == ['}']
	assert stops.map(it.replace) == ['break }']
	// A test whose items all sit in one group passes it: vlang/v PR 33063, adversarial round 3
	// (2026-11-30), preincludes moved out of the first tagged group only.
	assert stops[0].note.ends_with(': the loop stops after the first item that gets past its skips')
}

// gen_from writes `text` to a temporary file and returns the mutants generated for `names`.
fn gen_from(tag string, text string, names []string) []Mutant {
	path := os.join_path(os.vtmp_dir(), 'vprobe_${tag}_${os.getpid()}.v')
	os.write_file(path, text) or { panic(err) }
	defer {
		os.rm(path) or {}
	}
	return generate_mutants(path, names)
}

fn test_generate_mutants_takes_a_pub_fn_and_keeps_the_clause_order() {
	ms := gen_from('pubfn', 'pub fn p(a bool, b bool) {\n\tif a && b {\n\t\treturn\n\t}\n}\n', [
		'p',
	])
	drops := ms.filter(it.note.ends_with(': clause dropped'))
	assert drops.map(it.find) == ['a && ', ' && b']
	assert ms.any(it.note.ends_with(': guard always fires'))
}

fn test_generate_mutants_forces_off_only_an_if_guard_that_skips_or_returns() {
	text := 'fn f(a bool, o ?int) int {\n\tfor a {\n\t\treturn 1\n\t}\n\tif a { x = 2 }\n\treturn 3\n\tif v := o {\n\t\treturn v\n\t}\n\tif a {\n\t\ty := 2\n\t}\n\tif a {\n\t\tcontinue\n\t}\n\tif a {\n\t\t// a comment\n\t\tbreak\n\t}\n\treturn 0\n}\n'
	never := gen_from('never', text, ['f']).filter(it.note.ends_with(': guard never fires'))
	assert never.map(it.line) == [13, 16]
}

fn test_generate_mutants_stops_at_the_end_of_a_file_that_ends_inside_a_guard() {
	// No line after the guard, and only comments after another: nothing to read past the end.
	last := gen_from('lastif', 'fn f(a bool) {\n\tif a {', ['f'])
	assert last.any(it.note.ends_with(': guard always fires'))
	comments := gen_from('cmtif', 'fn f(a bool) {\n\tif a {\n\t\t// one\n\t\t// two', ['f'])
	assert comments.any(it.note.ends_with(': guard always fires'))
}

fn test_generate_mutants_drops_each_wrapper_call_in_order_and_none_in_a_comment() {
	text := 'fn norm(s string) string {\n\treturn trim2(s) + other(s) + norm(s)\n}\n\nfn trim2(s string) string {\n\treturn s\n}\n\nfn other(s string) string {\n\treturn s\n}\n\nfn f(a string, b string) string {\n\t// z := norm(a)\n\treturn norm(a) + trim2(norm(b))\n}\n'
	in_f := gen_from('wrap', text, ['f']).filter(it.note.contains('() dropped'))
	assert in_f.map(it.note.all_after(': ')) == ['norm() dropped', 'norm() dropped', 'trim2() dropped']
	assert in_f.all(it.line == 15)
	assert in_f.map(it.find) == ['norm(a)', 'norm(b)', 'trim2(norm(b))']
	assert in_f.map(it.replace) == ['a', 'b', 'norm(b)']
	// Inside a wrapper, its own calls are left alone and every other wrapper's are dropped.
	in_norm := gen_from('wrap2', text, ['norm']).filter(it.note.contains('() dropped'))
	assert in_norm.map(it.note.all_after(': ')) == ['trim2() dropped', 'other() dropped']
}

fn test_respelling_drops_takes_the_calls_that_only_clean_up_a_string() {
	// Every method of the list, once on a line.
	for call in ['.to_lower()', '.to_lower_ascii()', '.to_upper()', '.to_upper_ascii()', '.trim_space()',
		'.trim_space_left()', '.trim_space_right()', ".trim('x')", ".trim_left('x')", ".trim_right('x')",
		".trim_string_left('x')", ".trim_string_right('x')"] {
		line := '\tif s${call} == w {'
		assert respelling_drops(line) == [RespellingDrop{call, '', call}], line
	}
	// The line of the miss: the call stands behind an index and before a list.
	assert respelling_drops("\treturn words[i - 1].text.to_lower_ascii() in ['qword', 'double']").map(it.call) == [
		'.to_lower_ascii()',
	]
	// A chain loses one call at a time, and an argument may hold a bracket, a quote or a call.
	assert respelling_drops('\tx := s.trim_space().to_lower()').map(it.call) == [
		'.trim_space()',
		'.to_lower()',
	]
	assert respelling_drops("\tx := s.trim(')').trim_left('\\'(').trim_right(cut.to_lower())").map(it.call) == [
		".trim(')')",
		".trim_left('\\'(')",
		'.trim_right(cut.to_lower())',
		'.to_lower()',
	]
	// After a string that ends in a backslash, the line goes on as code.
	assert respelling_drops("\tx := s.trim_right('\\\\').to_lower()").map(it.call) == [
		".trim_right('\\\\')",
		'.to_lower()',
	]
}

fn test_respelling_drops_takes_each_of_two_equal_calls() {
	line := '\treturn a.to_lower() == b.to_lower()'
	drops := respelling_drops(line)
	assert drops.map(line.count(it.find)) == [1, 1]
	assert drops.map(line.replace_once(it.find, it.replace)) == [
		'\treturn a == b.to_lower()',
		'\treturn a.to_lower() == b',
	]
}

fn test_respelling_drops_leaves_everything_else_alone() {
	for line in [
		// Text in quotes and in comments.
		"\tx := 's.to_lower()'",
		'\tx := "it\'s s.trim_space()"',
		"\tx := 'a\\\\' // s.to_lower()",
		'\t// x := s.to_lower()',
		'\tx := y // s.to_lower()',
		// Calls that cut or rewrite, longer names, plain functions.
		"\tx := s.all_before('a').replace('b', 'c')",
		'\tx := s.to_lower_case()',
		'\tx := to_lower(s)',
		'\tx := s.to_lower',
		'\tx := s.to_lower == (y)',
		// The call closes on another line.
		'\tx := s.trim(',
		// `array.trim` shortens an array in place, and nothing is left when it is dropped.
		'\ta.items.trim(n)',
	] {
		assert respelling_drops(line) == []RespellingDrop{}, line
	}
	// A string's `trim` that is the value of a block, or that takes a name, is still one.
	assert respelling_drops("\ts.trim('x')").map(it.call) == [".trim('x')"]
	assert respelling_drops('\treturn s.trim(cut)').map(it.call) == ['.trim(cut)']
	assert respelling_drops('\ts.trim(cut).to_lower()').map(it.call) == ['.trim(cut)', '.to_lower()']
	assert respelling_drops('\tname.to_upper()').map(it.call) == ['.to_upper()']
}

fn test_generate_mutants_drops_each_respelling_call_of_a_named_function() {
	text := 'fn f(a string) bool {\n\tk := a.trim_space()\n\treturn k.to_lower() == a.to_lower()\n}\n\nfn g(a string) string {\n\treturn a.to_lower()\n}\n'
	ms := gen_from('respell', text, ['f']).filter(it.note.ends_with(' is left out'))
	assert ms.map(it.line) == [2, 3, 3]
	assert ms.map(it.note) == ['f: .trim_space() is left out', 'f: .to_lower() is left out',
		'f: .to_lower() is left out']
	lines := text.split('\n')
	assert ms.map(lines[it.line - 1].replace_once(it.find, it.replace)) == ['\tk := a',
		'\treturn k == a.to_lower()', '\treturn k.to_lower() == a']
}

fn test_generate_mutants_answers_a_lone_comparison_both_ways_and_leaves_a_compound_one() {
	ms := gen_from('lone', 'fn f(a int, b int, c bool) {\n\tok := a == b\n\tboth := a == b && c\n}\n',
		['f'])
	answers := ms.filter(it.note.contains(': the answer is always '))
	assert answers.map(it.line) == [2, 2]
	assert answers.map(it.replace) == ['true', 'false']
	assert answers.all(it.find == 'a == b')
}

fn test_generate_mutants_names_the_file_of_each_mutant_and_finds_it_on_its_line() {
	// One line of each kind: clause, guard (both ways), release, field write, literal field, lone
	// comparison, loop with a skip, wrapper call, respelling call.
	text := "fn norm(s string) string {\n\treturn s\n}\n\nfn f(mut c Conn, a bool, b bool, xs []string) bool {\n\tif a && b {\n\t\treturn false\n\t}\n\tC.free(c.p)\n\tc.at = 1\n\tc.st = St{\n\t\tid: 1\n\t}\n\tok := c.n == 2\n\tfor x in xs {\n\t\tif x == '' {\n\t\t\tcontinue\n\t\t}\n\t\tc.add(norm(x.trim_space()))\n\t}\n\treturn ok\n}\n"
	path := os.join_path(os.vtmp_dir(), 'vprobe_files_${os.getpid()}.v')
	os.write_file(path, text)!
	defer {
		os.rm(path) or {}
	}
	lines := text.split('\n')
	ms := generate_mutants(path, ['f'])
	kinds := ['clause dropped', 'guard always fires', 'guard never fires', 'the release is dropped',
		'the field write is dropped', 'the field is left out of the literal', 'the answer is always',
		'the loop sees', 'the loop stops', 'norm() dropped', '.trim_space() is left out']
	for kind in kinds {
		assert ms.any(it.note.contains(kind)), kind
	}
	for m in ms {
		assert m.file == path, m.note
		assert m.find != '' && lines[m.line - 1].contains(m.find), m.note
	}
}

fn test_generate_mutants_names_the_first_function_that_is_not_there() {
	dir := os.join_path(os.vtmp_dir(), 'vprobe_names_${os.getpid()}')
	os.mkdir_all(dir) or { panic(err) }
	defer {
		os.rmdir_all(dir) or {}
	}
	src := os.join_path(dir, 'src.v')
	empty := os.join_path(dir, 'empty.v')
	spec := os.join_path(dir, 'spec.json')
	os.write_file(src, 'fn a() {\n}\n') or { panic(err) }
	os.write_file(empty, '') or { panic(err) }
	// A Windows path holds backslashes, which a JSON string must escape.
	src_json := src.replace('\\', '\\\\')
	empty_json := empty.replace('\\', '\\\\')
	os.write_file(spec, '{"build": "true", "test": "true", "source": "${src_json}", "functions": ["a", "gone_one", "gone_two"], "changed_from": "${empty_json}", "mutants": []}') or {
		panic(err)
	}
	vprobe := os.join_path(os.dir(@FILE), 'vprobe.v')
	res := os.exec([@VEXE, '-w', 'run', vprobe, 'mutate', spec, '--list'])
	assert res.exit_code == 2, res.output
	assert res.output.contains('no function gone_one in'), res.output
}

// edits_of is what neighbour_edits plans for `line`, one `find|replace` each.
fn edits_of(line string) []string {
	return neighbour_edits(line).map('${it.find}|${it.replace}')
}

fn test_neighbour_edits_give_each_operator_its_neighbours() {
	// vlang/v branch claude/quic-tls-server-handshake (adversarial round 2, 2026-12-19):
	// `random.len != 32` passed every test as `random.len < 32` (rev 185).
	assert edits_of('\tif a.len != 32 {') == ['a.len != 32|a.len < 32', 'a.len != 32|a.len > 32']
	assert edits_of('\tif a == 0x1f {') == ['a == 0x1f|a <= 0x1f', 'a == 0x1f|a >= 0x1f']
	assert edits_of('\tok := a < b.len') == ['a < b.len|a <= b.len']
	assert edits_of('\tok := a <= 1_000') == ['a <= 1_000|a < 1_000']
	assert edits_of('\treturn f(a, b).len > c') == ['b).len > c|b).len >= c']
	assert edits_of('\treturn 5 >= a') == ['5 >= a|5 > a']
	assert edits_of('\treturn (5 > a)') == ['(5 > a|(5 >= a']
	// A number that is no length is compared with 0 as with any other.
	assert edits_of('\tif rc != 0 {') == ['rc != 0|rc < 0', 'rc != 0|rc > 0']
	assert edits_of('\tif 0 < n {') == ['0 < n|0 <= n']
	// -1 % 4 is -1, so a remainder against 0 has neighbours that differ.
	assert edits_of('\tif a % 4 != 0 {') == ['4 != 0|4 < 0', '4 != 0|4 > 0']
	// A mask against another number, and `&&` in front of a comparison with 0, are no such case.
	assert edits_of('\tif (a & 3) == 1 {') == ['3) == 1|3) <= 1', '3) == 1|3) >= 1']
	assert edits_of('\tif a && b == 0 {') == ['b == 0|b <= 0', 'b == 0|b >= 0']
	assert edits_of('5 > a') == ['5 > a|5 >= a']
}

fn test_neighbour_edits_take_each_clause_and_tell_equal_texts_apart() {
	assert edits_of('\tif a > 1 && b.len < 2 || c {') == ['a > 1|a >= 1', 'b.len < 2|b.len <= 2']
	// `a > 1` stands in `a > 12` too: the line up to its end occurs once.
	assert edits_of('\tok := a > 1 || a > 12') == ['\tok := a > 1|\tok := a >= 1', 'a > 12|a >= 12']
}

fn test_neighbour_edits_move_a_bound_in_brackets_by_one() {
	// The same round: `der[..der.len - 1]` passed every test as `der[..der.len - 2]` (rev 185).
	assert edits_of('\tx := der[..der.len - 1].clone()') == [
		'der[..der.len - 1|der[..der.len - 0',
		'der[..der.len - 1|der[..der.len - 2',
	]
	assert edits_of('\tx := d[d.len - 10]') == ['d[d.len - 10|d[d.len - 9', 'd[d.len - 10|d[d.len - 11']
	assert edits_of('\tx := d[d.len - 0]') == ['d[d.len - 0|d[d.len - 1']
	assert edits_of('\tx := d[f(d.len - 1)]') == ['d[f(d.len - 1|d[f(d.len - 0',
		'd[f(d.len - 1|d[f(d.len - 2']
	assert edits_of('\tx := d[d.len - 1] + e[d.len - 1]') == ['d[d.len - 1|d[d.len - 0',
		'd[d.len - 1|d[d.len - 2', 'e[d.len - 1|e[d.len - 0', 'e[d.len - 1|e[d.len - 2']
}

fn test_neighbour_edits_leave_everything_else_alone() {
	for line in [
		// A length against 0: no length is below 0, and other kinds plant the fixed answers.
		'\tif a.len == 0 {',
		'\tif a.len != 0 {',
		'\tif a.len > 0 {',
		'\tif 0 < a.len {',
		'\tif (0 < a.len) {',
		// A mask against 0.
		'\tif (a & 0x80) == 0 {',
		// A changed loop header can run without end.
		'\tfor a.len < 32 {',
		'\tfor i := 0; i < 32; i++ {',
		'\touter: for i := 0; i < 32; i++ {',
		// Comments, strings and runes.
		'\t// if a.len != 32 {',
		'\tx := 1 // a.len != 32, d[d.len - 1]',
		"\tx := 'a.len != 32 [d.len - 1]'",
		'\tx := "it\\" a.len != 32"',
		"\tx := a == `'` || b == ` `",
		// A negative number.
		'\tif n != -1 {',
		// No number and no length; a float; a shift; a bound out of brackets or by a name.
		'\tif a != b || a == .member || a < 1.5 {',
		'\tx := a << 3',
		'\tx := d.len - 1',
		'\tx := d[0] + f(d.len - 1)',
		'\tx := d[d.len - n]',
		'\tx := d[d.len - 1.5]',
		'\tx := d[d.len - (n + 1)]',
		'\tx := d[d.len + 1]',
		'\tx := d[n - 1]',
		// The other side stands on the next line.
		'\tx := a.len == ',
		'\tx := a.len ==',
		'',
	] {
		assert edits_of(line) == [], line
	}
	// After a string and after a closed bracket the line is read on.
	assert edits_of("\tif a == 'x]' && b.len != 3 {").len == 2
	assert edits_of('\tx := a[1] + b[b.len - 1]').len == 2
}

fn test_generate_mutants_tries_the_neighbours_of_a_named_function() {
	ms := gen_from('neighbour', 'fn f(a []u8) bool {\n\tif a.len != 32 {\n\t\treturn false\n\t}\n\treturn g(a[..a.len - 1])\n}\n\nfn other(a []u8) bool {\n\treturn a.len == 7\n}\n',
		['f'])
	got := ms.filter(it.note.contains('is its neighbour') || it.note.contains('is one off'))
	assert got.map('${it.line}|${it.note}|${it.find}|${it.replace}') == [
		'2|f: the comparison is its neighbour|a.len != 32|a.len < 32',
		'2|f: the comparison is its neighbour|a.len != 32|a.len > 32',
		'5|f: the bound is one off|g(a[..a.len - 1|g(a[..a.len - 0',
		'5|f: the bound is one off|g(a[..a.len - 1|g(a[..a.len - 2',
	]
	assert got.all(it.file != '')
}

fn test_generate_mutants_ends_a_function_in_a_file_with_crlf_lines() {
	ms := gen_from('crlf', 'fn f(a int) bool {\r\n\treturn a == 2\r\n}\r\n\r\nconst after = St{\r\n\tid: 1\r\n}\r\n',
		['f'])
	assert ms.len > 0
	assert ms.all(it.line == 2), ms.map('${it.line} ${it.note}').str()
}

fn test_append_statement_takes_only_a_statement_that_adds_to_a_list() {
	// vlang/v branch claude/quic-tls-server-handshake (adversarial round 1, 2026-12-18): without
	// this line every test passed, as nothing reads the transcript afterwards (rev 205).
	assert append_statement('\th.transcript << framed_message') or { '' } == 'h.transcript << framed_message'
	assert append_statement('\t_out << x') or { '' } == '_out << x'
	assert append_statement('out << [u8(1), 2]') or { '' } == 'out << [u8(1), 2]'
	assert append_statement('\tby_key[k].items << f(a, b)!') or { '' } == 'by_key[k].items << f(a, b)!'
	assert append_statement("\tout_2 << 'a, {'") or { '' } == "out_2 << 'a, {'"
	assert append_statement('\tout << a << b') or { '' } == 'out << a << b'
	assert append_statement("\ta << 'b\\'c // d'") or { '' } == "a << 'b\\'c // d'"
	assert append_statement("\ta << 'b' // it's") or { '' } == "a << 'b' // it's"
	// A bracket or a `//` in double quotes is text.
	assert append_statement('\ta << "("') or { '' } == 'a << "("'
	assert append_statement('\ta << "b // c"') or { '' } == 'a << "b // c"'
	for note in ["it's", 'see (', 'a, b,', '//'] {
		line := '\ta << b // ${note}'
		assert append_statement(line) or { '' } == line.trim_space(), line
	}
	for line in [
		// A shift, whose answer is used.
		'\tx := a << 3',
		'\treturn a << 3',
		'\tf(a << 3)',
		'\tif a << 3 == b {',
		'\t1 << n',
		// Something besides a name before the `<<`, at its start, middle and end.
		'\t*a << x',
		'\ta.b(c).d << x',
		'\ta.b() << x',
		'\tunsafe { a << x }',
		'\t<< x',
		// A comment, and no append at all.
		'\t// a << x',
		'\ta = x',
		'',
		// A value that goes on to a further line.
		'\ta << Foo{',
		'\ta << f(b,',
		'\ta << f(b',
		'\ta << b,',
		'\ta << b +',
		'\ta << b -',
		'\ta << b *',
		'\ta << b /',
		'\ta << b |',
		'\ta << b &',
		"\ta << 'b",
		"\ta << 'b // c",
		'\ta << f(b, // )',
		'\ta << b, // c',
		// A block on one line.
		'\t.x { a << b }',
		'\telse { a << b }',
		'\ta << ',
	] {
		assert append_statement(line) == none, line
	}
}

fn test_generate_mutants_drops_each_append_of_a_named_function() {
	ms := gen_from('append', 'fn f(mut a []int) {\n\ta << 1\n\ta << [\n\t\t2,\n\t]\n\ta << 3\n}\n\nfn other(mut a []int) {\n\ta << 4\n}\n',
		['f']).filter(it.note.contains('the append is dropped'))
	assert ms.map('${it.line}|${it.note}|${it.find}|${it.replace}') == [
		'2|f: the append is dropped|a << 1|',
		'6|f: the append is dropped|a << 3|',
	]
	assert ms.all(it.file != '')
}

fn test_generate_mutants_keeps_the_call_of_a_dropped_append() {
	// Without the read itself the loop around it never ends, and a run stood still for its whole
	// limit (rev 205).
	ms := gen_from('append_call', 'fn f(mut r R, mut a []string, mut b []u8) ! {\n\tfor !r.at_end() {\n\t\ta << r.vector(1)!.bytestr() // it\'s one\n\t}\n\tb << [u8(1), 2]\n\tb << x // see f()\n\tb << `"` // f()\n}\n',
		['f']).filter(it.note.contains('the append is dropped'))
	assert ms.map('${it.line}|${it.find}|${it.replace}') == [
		"3|a << r.vector(1)!.bytestr() // it's one|_ = r.vector(1)!.bytestr()",
		'5|b << [u8(1), 2]|_ = [u8(1), 2]',
		'6|b << x // see f()|',
		'7|b << `"` // f()|',
	]
}

fn test_generate_mutants_keeps_what_runs_in_the_value_of_a_dropped_append() {
	// Without a call there is still a skip, a receive or a propagation to keep: a test that catches
	// its loss says nothing about the append (rev 205).
	ms := gen_from('append_effect', "fn f(mut a []int, m map[string]int, ch chan int, s S) ! {\n\tfor {\n\t\ta << m['k'] or { continue }\n\t}\n\ta << <-ch\n\ta << m['k']!\n\ta << s.opt?\n\ta << m['k']!.len\n\ta << s.len\n}\n",
		['f']).filter(it.note.contains('the append is dropped'))
	assert ms.map('${it.line}|${it.replace}') == [
		"3|_ = m['k'] or { continue }",
		'5|_ = <-ch',
		"6|_ = m['k']!",
		'7|_ = s.opt?',
		"8|_ = m['k']!.len",
		'9|',
	]
}

fn test_neighbour_edits_look_at_the_first_entry_only() {
	// The same round: `tls_version_1_3 !in versions` passed every test as a look at
	// `versions[0]`, as each list held the wanted version alone (rev 205).
	assert edits_of('\tif v !in versions {') == ['!in versions|!in versions#[..1]']
	// The list is what is cut, so a left side of any length and a list of any element type are
	// planted: a look written with `list[0] ==` did not compile for a sum type, an option or
	// `a + b in xs`, and was dropped as not applicable (rev 205).
	for line, want in {
		'\treturn a.b in h.list':        'in h.list|in h.list#[..1]'
		'\tif a + b in xs {':            'in xs|in xs#[..1]'
		'\tok := !done && a - b !in xs': '!in xs|!in xs#[..1]'
		'\tok := f(a, b) in xs':         'in xs|in xs#[..1]'
		'\tok := f(b in xs)':            'in xs|in xs#[..1]'
		'\tok := a[b in xs]':            'in xs|in xs#[..1]'
		'\tif !(a in xs) {':             'in xs|in xs#[..1]'
		'x in xs':                       'in xs|in xs#[..1]'
		'\tok := f(b in xs, c)':         'in xs|in xs#[..1]'
		'\tok := G{ v: b in xs}':        'in xs|in xs#[..1]'
	} {
		assert edits_of(line) == [want], line
	}
	assert edits_of('\tif a in xs || a in xs2 {') == [
		'\tif a in xs|\tif a in xs#[..1]',
		'in xs2|in xs2#[..1]',
	]
	assert edits_of('\tif a in xs || b in xs {') == [
		'\tif a in xs|\tif a in xs#[..1]',
		'\tif a in xs || b in xs|\tif a in xs || b in xs#[..1]',
	]
	assert neighbour_edits('\tif a in xs || a in xs2 {').map(it.what) == [
		'the look is at the first entry only',
		'the look is at the first entry only',
	]
	for line in [
		// A loop, also one behind a label or written for each item at compile time.
		'\tfor x in xs {',
		'\touter: for x in xs {',
		'\t\$for x in xs {',
		// A list written out, a range, a call, an index: no name that is the whole list.
		'\tif x in [1, 2] {',
		'\tif x in 1 .. 5 {',
		'\tif x in lo..hi {',
		// vfmt writes a range with a space on each side of the dots.
		'\tif x in lo .. hi {',
		'\tif x !in h.lo .. h.hi {',
		'\tif x in f(y) {',
		'\tif x in xs[1..] {',
		'\tif x in xs? {',
		// Comments and text.
		'\t// if x in xs {',
		"\ty := 'x in xs'",
		'\tif x in ',
		'\tif x in',
		'\tin xs',
	] {
		assert edits_of(line) == [], line
	}
}

fn test_generate_mutants_plants_a_list_look_whatever_a_map_is_named() {
	// `xs` is a map in one function and a list in the next: a guess from the file's text took the
	// list for the map and planted nothing (rev 205). On a map the edit does not compile, so the
	// compiler tells them apart.
	ms := gen_from('first_entry', 'fn a() bool {\n\txs := map[int]int{}\n\treturn 1 in xs\n}\n\nfn b(xs []int) bool {\n\treturn 2 in xs\n}\n',
		['a', 'b']).filter(it.note.contains('the first entry only'))
	assert ms.map('${it.line}|${it.note}|${it.find}|${it.replace}') == [
		'3|a: the look is at the first entry only|in xs|in xs#[..1]',
		'7|b: the look is at the first entry only|in xs|in xs#[..1]',
	]
}

fn test_closes_on_line_counts_brackets_and_quotes_apart() {
	for code in ['', 'a', 'f(a, [1])', "'a)'", "'it\\'s' + (b)", '`(`', '{ a }'] {
		assert closes_on_line(code), code
	}
	// An open quote is not made up for by a bracket closed too often.
	for code in ['f(a', 'a)', "'a", "'a\\'", ") 'x", '[1, (2]'] {
		assert !closes_on_line(code), code
	}
}

// The tests from here to the end are of `code_view` and of its callers: text that a loop over
// quotes alone misreads (a raw string that ends in a backslash, a `/* */` comment, a quote or `//`
// inside an interpolation or a string), and the edges of what each caller takes.

fn test_append_statement_reads_a_raw_string_that_ends_in_a_backslash() {
	assert append_statement("\ta << r'x\\'") or { '' } == "a << r'x\\'"
}

fn test_clause_drops_reads_past_a_raw_string_that_ends_in_a_backslash() {
	assert clause_drops("\tif s == r'\\' && a {") == ["s == r'\\' && ", ' && a']
}

fn test_block_start_finds_the_block_after_a_raw_string_that_ends_in_a_backslash() {
	assert clause_drops("\tx := if s == r'\\' && a { 1 } else { 2 }") == [
		"s == r'\\' && ",
		' && a',
	]
}

fn test_group_drops_reads_past_a_raw_string_that_ends_in_a_backslash() {
	assert clause_drops("\tf(r'\\', a && b)") == ['a && ', ' && b']
}

fn test_top_level_comparison_reads_past_a_raw_string_that_ends_in_a_backslash() {
	assert top_level_comparison("r'\\' == s")
	assert !top_level_comparison('a /* b == c */')
}

fn test_respelling_drops_reads_past_a_raw_string_that_ends_in_a_backslash() {
	assert respelling_drops("\tx := r'\\' + s.to_lower()").map(it.call) == ['.to_lower()']
	assert respelling_drops('\tx := a /* s.to_lower() */').map(it.call) == []
}

fn test_closes_on_line_reads_raw_strings_and_comments() {
	assert closes_on_line("f(r'\\')")
	assert closes_on_line('a /* ( */')
}

fn test_without_comment_reads_a_raw_string_that_ends_in_a_backslash() {
	assert without_comment("a << r'\\' // c") == "a << r'\\'"
	assert without_comment('a << x /* // */') == 'a << x /* // */'
	// Where one block comment ends and the next starts, or a `//` comment follows one.
	assert without_comment('a /* y *//* z */ b') == 'a /* y *//* z */ b'
	assert without_comment('a /* y */// c') == 'a /* y */'
}

fn test_neighbour_edits_reads_raw_strings_and_comments() {
	assert edits_of("\tif s == r'\\' && n > 0 {") == ['n > 0|n >= 0']
	assert edits_of('\tx := a /* n > 0 */') == []
}

fn test_matching_paren_reads_past_a_raw_string_that_ends_in_a_backslash() {
	assert matching_paren("f(r'\\')", 1) == 6
}

fn test_find_calls_does_not_split_an_argument_at_a_quoted_comma() {
	assert find_calls("x := f('a,b', c)", 'f').map(it.arg1) == ["'a,b'"]
}

fn test_state_check_mutants_reads_slashes_in_a_string_as_text() {
	states := {
		'data': ['head', 'data', 'end']
	}
	ms := state_check_mutants('p.v', 3, "\tif s == 'a//' && r.mode == .data {", 'f', states)
	assert ms.map(it.find) == ['r.mode == .data', 'r.mode == .data']
	// A check inside an interpolation is a check.
	assert state_check_mutants('p.v', 3, "\tx := '\${r.mode == .data}'", 'f', states).len == 2
}

fn test_a_call_inside_an_interpolation_is_found() {
	line := "x := 'a \${f(g(1, 2), c)} b'"
	assert matching_paren(line, line.index_u8(`(`)) == line.len - 5
	assert find_calls(line, 'f').map(it.arg1) == ['g(1, 2)']
}

fn test_changed_constants_keeps_slashes_in_a_string() {
	dir := os.join_path(os.vtmp_dir(), 'vprobe_const_${os.getpid()}')
	os.mkdir_all(dir)!
	defer {
		os.rmdir_all(dir) or {}
	}
	base := os.join_path(dir, 'base.v')
	head := os.join_path(dir, 'head.v')
	os.write_file(base, 'module main\n')!
	os.write_file(head, "module main\n\nconst url = 'http://x' // c\n")!
	assert changed_constants(base, head).map(it.raw) == ["'http://x'"]
}

fn test_code_view_blanks_the_inside_of_quotes_and_comments() {
	for line, want in {
		'':                        ''
		'a + b':                   'a + b'
		"s == 'a b' && c":         "s == '___' && c"
		'"x" + `y`':               '"_" + `_`'
		"r'\\' && a":              "r'_' && a"
		"c'x' + 1":                "c'_' + 1"
		'\'a \${f("}")} b\' + y':  "'_____________' + y"
		"'a \${'b \${c} d'} e' x": "'_________________' x"
		'a // b "c"':              'a //      '
		'a /* x && */ b':          'a /*      */ b'
		'x /* a /* b */ c */ y':   'x /*             */ y'
		"'// not' /* 'q' */":      "'______' /*     */"
		"'' + a":                  "'' + a"
		'a /*/':                   'a /* '
		'a // b */':               'a //     '
		"'a \${'b'} c' + d":       "'__________' + d"
	} {
		view, open := code_view(line)
		assert view == want, line
		assert !open, line
	}
	// A quote that is left open, and a comment that is.
	for line, want in {
		"a + 'bc":     "a + '__"
		"'a\\'":       "'__'"
		"x := 'a \${": "x := '____"
		'`a':          '`_'
	} {
		view, open := code_view(line)
		assert view == want, line
		assert open, line
	}
	view, open := code_view('a /* b')
	assert view == 'a /*  '
	assert !open
}

fn test_code_view_reads_an_empty_comment_and_a_literal_that_opens_the_line() {
	view, open := code_view('a /**/ b')
	assert view == 'a /**/ b'
	assert !open
	inner, left_open := code_view("'a \${")
	assert inner == "'____"
	assert left_open
}

fn test_clause_drops_at_the_edges_of_a_condition() {
	// A blank after the block's brace, an operator with nothing before it, one with nothing after.
	assert clause_drops('\tif a && b {  ') == ['a && ', ' && b']
	assert clause_drops('\treturn  && b') == []
	assert clause_drops('\treturn a && ') == ['a && ', ' && ']
	// A bracket closed that the condition did not open hides the block.
	assert block_start('if a) {', 3) == 'if a) {'.len
}

fn test_top_level_comparison_counts_brackets_and_takes_each_operator() {
	assert top_level_comparison('f(a, b) == c')
	assert !top_level_comparison('f(a == b)')
	assert !top_level_comparison('a) == b')
	assert top_level_comparison('a == b), c')
	assert top_level_comparison('a != b')
	assert top_level_comparison('a !is B')
}

fn test_changed_constants_trims_an_aligned_name_and_a_spaced_value() {
	base := tmp_file('trim_base.v', '')
	head := tmp_file('trim_head.v', 'const (\n\tc    = 8\n)\nconst d =  5\n')
	defer {
		os.rm(base) or {}
		os.rm(head) or {}
	}
	got := changed_constants(base, head)
	assert got.map(it.name) == ['c', 'd']
	assert got.map(it.raw) == ['8', '5']
}

fn test_find_calls_takes_only_a_whole_call_of_that_name() {
	calls := find_calls('f( a ) + xf(b) + a_f(c) + s.f(d)', 'f')
	assert calls.map(it.arg1) == ['a']
	assert calls.map(it.name) == ['f']
	assert find_calls('x := f(a', 'f') == []CallSite{}
}
