# Runs the committed (old) and the reworked (new) watchdog test with one extra environment variable
# whose NAME=value entry has each length from 60 to 140, and counts the failing runs of each.
# trace: for length 103 the variable ZQ_COLLIDE gets 103 - 11 = 92 'a' characters ('ZQ_COLLIDE=' is 11
#   long); old.exe and new.exe run with it; a run whose output has 'Left value' counts as a failure.
# controls: with no extra variable both old.exe and new.exe pass; the old test at entry length 99 or
#   103 failed for the refuters with [5, 0, 0, 0, 5] (it depends on the pid digits, so not every run).
$wt = 'S:\repo\vlang-wt\vlib-to-wide-leaks'
$out = 'S:\temp\claude\s\234395325191\scratchpad\wdmut'
$t = 'vlib/gg/multiwindow_probe_watchdog_allocations_windows_test.c.v'
Set-Location $wt
git show "HEAD:$t" | Out-File -Encoding utf8NoBOM "$out\old_test.c.v"
New-Item -ItemType Directory -Force "$wt\vlib\gg\zz_sweep_tmp" | Out-Null
Copy-Item "$out\old_test.c.v" "$wt\vlib\gg\zz_sweep_tmp\old_allocations_windows_test.c.v"
& "$wt\v.exe" -gc none -d track_heap -nocache -o "$out\old.exe" "vlib/gg/zz_sweep_tmp/old_allocations_windows_test.c.v"
"old build $LASTEXITCODE"
Remove-Item -Recurse -Force "$wt\vlib\gg\zz_sweep_tmp"
& "$wt\v.exe" -gc none -d track_heap -nocache -o "$out\new.exe" $t
"new build $LASTEXITCODE"
foreach ($exe in 'old', 'new') {
	$o = & "$out\$exe.exe" 2>&1 | Out-String
	"control $exe no extra variable: " + $(if ($o -match 'Left value') { 'FAIL' } else { 'pass' })
}
$fails = @{ old = @(); new = @() }
foreach ($len in 60..140) {
	$env:ZQ_COLLIDE = 'a' * ($len - 11)
	foreach ($exe in 'old', 'new') {
		$o = & "$out\$exe.exe" 2>&1 | Out-String
		if ($o -match 'Left value[^`]*`([^`]*)`') { $fails[$exe] += "$len $($Matches[1])" }
	}
}
Remove-Item Env:ZQ_COLLIDE
"old failures: $($fails.old.Count)"; $fails.old
"new failures: $($fails.new.Count)"; $fails.new
