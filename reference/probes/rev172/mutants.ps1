# Applies one hand mutant at a time to the worktree, builds vmut.exe, restores the file at once,
# then runs the tests with vmut.exe and prints which test functions failed.
# trace: for mutant A, $file = vlib/v/gen/c/cleanc.v, $old = "g.trim_defers(defer_start)" (one occurrence
#        inside the .block case), $new = "", vmut.exe is built from the mutated tree, the file is restored
#        from $backup before any test runs, and the e2e test is run with vmut.exe.
# controls: mutant NONE (no edit) must pass every test; mutant D (no-C-type check disabled) must fail
#           test_block_expression_value_with_no_c_type_is_an_error.
param([string[]]$Only, [string[]]$TestFiles)
$ErrorActionPreference = 'Stop'
# pwsh -File passes `-Only NONE,D` as one string; split it.
$Only = @($Only | ForEach-Object { $_ -split ',' } | Where-Object { $_ })
$root = 'S:\repo\vlang-wt\comptime-if-defer'
$out = 'S:\temp\claude\s\584420986347\scratchpad\adv_mutants'
New-Item -ItemType Directory -Force $out | Out-Null
$mutants = @(
	@{ id = 'NONE'; file = ''; old = ''; new = '' },
	@{ id = 'D'; file = 'vlib/v/gen/c/fn.v'; old = 'if c_type.len == 0 {'; new = 'if false {' },
	@{ id = 'A'; file = 'vlib/v/gen/c/cleanc.v'; old = "`t`t`t`tg.trim_defers(defer_start)`n`t`t`t} else if node.children_count > 0 {"; new = "`t`t`t} else if node.children_count > 0 {" },
	@{ id = 'B'; file = 'vlib/v/gen/c/cleanc.v'; old = 'defer_start := g.defers.len' + "`n`t`t`t`tg.write('({')"; new = 'defer_start := 0' + "`n`t`t`t`tg.write('({')" },
	@{ id = 'E'; file = 'vlib/v/gen/c/stmt.v'; old = "fn (mut g FlatGen) gen_loop_control_defers(label string, defer_end int) {`n`tg.gen_defers_range(g.branch_target_loop_defer_start(label), defer_end)`n}"; new = "fn (mut g FlatGen) gen_loop_control_defers(label string, defer_end int) {`n`t_ = label`n`t_ = defer_end`n}" },
	@{ id = 'C'; file = 'vlib/v/gen/c/fn.v'; old = "value_type := g.usable_expr_type(value_id)`n`tc_type := g.value_c_type(value_type)"; new = "value_type := g.usable_expr_type(value_id)`n`tc_type := g.tc.c_type(value_type)" }
)
$tests = @('vlib/v/tests/defer/defer_in_comptime_if_expr_test.v', 'vlib/v/gen/c/block_expr_defer_test.v')
if ($TestFiles) { $tests = @($TestFiles | ForEach-Object { $_ -split ',' } | Where-Object { $_ }) }
foreach ($m in $mutants) {
	if ($Only -and ($Only -notcontains $m.id)) { continue }
	$path = ''
	$backup = ''
	if ($m.file) {
		$path = Join-Path $root $m.file
		$backup = "$out\$($m.id).orig"
		$text = [IO.File]::ReadAllText($path)
		$count = ([regex]::Matches($text, [regex]::Escape($m.old))).Count
		if ($count -ne 1) { "$($m.id): old text found $count times, skipped"; continue }
		[IO.File]::WriteAllText($backup, $text)
		[IO.File]::WriteAllText($path, $text.Replace($m.old, $m.new))
	}
	# The mutant stays in place until the tests end: unit tests of v.gen.c compile it from source.
	try {
		& "$root\v_final.exe" -o "$root\vmut.exe" "$root\cmd\v" *> "$out\$($m.id).build.log"
		$built = $LASTEXITCODE
		$rc = -1
		if ($built -eq 0) {
			Push-Location $root
			& "$root\vmut.exe" test @tests *> "$out\$($m.id).test.log"
			$rc = $LASTEXITCODE
			Pop-Location
		}
	} finally {
		if ($backup) { [IO.File]::WriteAllText($path, [IO.File]::ReadAllText($backup)) }
	}
	if ($built -ne 0) { "$($m.id): build failed ($built), see $out\$($m.id).build.log"; continue }
	$failed = Select-String "$out\$($m.id).test.log" -Pattern 'FAIL.*(test_\w+|_test\.v)|assert|error:' | Select-Object -First 6 | ForEach-Object { $_.Line.Trim() }
	"$($m.id): test exit $rc"
	$failed | ForEach-Object { "    $_" }
}
