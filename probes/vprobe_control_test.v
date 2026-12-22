// Tests of `control_every`, how often `vprobe mutate` runs the unmutated tests between mutants.
// Run: v test probes/vprobe_control_test.v
module main

// controls_after counts the controls a worker runs after `applied` applied mutants when
// `control_every` is `raw` and `queue_after` says whether jobs are left after each one: only the
// last mutant has none.
fn controls_after(raw int, applied int) int {
	every := control_every_of(raw) or { panic(err) }
	mut ran := 0
	for tested in 1 .. applied + 1 {
		if control_due(tested, every, tested < applied) {
			ran++
		}
	}
	return ran
}

fn test_control_every_of_reads_zero_as_the_default_and_minus_one_as_never() {
	assert control_every_of(0)! == 4
	assert control_every_of(1)! == 1
	assert control_every_of(7)! == 7
	assert control_every_of(-1)! == 0
}

fn test_control_every_of_refuses_any_other_negative_number() {
	for bad in [-2, -4, -100] {
		control_every_of(bad) or {
			assert err.msg().contains('control_every'), err.msg()
			continue
		}
		assert false, 'accepted ${bad}'
	}
}

fn test_the_default_runs_a_control_after_every_fourth_mutant_that_leaves_jobs() {
	// 12 mutants: after the 4th and 8th; the 12th leaves no job, so no control follows it.
	assert controls_after(0, 12) == 2
	// 13 mutants: after the 4th, 8th and 12th
	assert controls_after(0, 13) == 3
	// a worker with fewer than four mutants runs none
	assert controls_after(0, 3) == 0
}

fn test_a_cadence_of_one_runs_a_control_after_every_mutant_but_the_last() {
	assert controls_after(1, 5) == 4
}

fn test_a_cadence_of_minus_one_runs_no_control_between_mutants() {
	assert controls_after(-1, 50) == 0
}

fn test_a_cadence_of_three_runs_one_after_each_third_mutant() {
	assert controls_after(3, 10) == 3
}
