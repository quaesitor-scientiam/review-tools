# maploop_probe: does vprobe mutate report a generated loop cut of a map loop as NOT APPLICABLE
# (and not INVALID), while the same cut of an array loop runs?
# trace: $tree = <scratchpad>\maploop_tree holds maploop.v (fn total over map[string]int, fn
#   total_arr over []int) and maploop_test.v; the spec's functions are total and total_arr;
#   vprobe writes its table to stdout, captured in $out.
# controls: total_arr's `#[..1]` cut must be KILLED (must run); total's `#[..1]` cut must be
#   NOT APPLICABLE (the claim). If the first is not KILLED, the probe is wrong.
$ErrorActionPreference = 'Stop'
$env:V_C_ERROR_BUG_REPORT_DISABLED = '1'
$sp = 'S:/temp/claude/s/745065725837/scratchpad'
$v = 'S:/repo/vlang-wt/os-survivor-tests/v.exe'
$vprobe = "$sp/vprobe.exe"
$tree = "$sp/maploop_tree"
$work = "$sp/maploop_work"
foreach ($d in @($tree, $work)) { if (Test-Path $d) { Remove-Item -Recurse -Force $d } }
New-Item -ItemType Directory -Force $tree | Out-Null
[IO.File]::WriteAllText("$tree/maploop.v", @'
module main

fn total(m map[string]int) int {
	mut t := 0
	for _, x in m {
		t += x
	}
	return t
}

fn total_arr(a []int) int {
	mut t := 0
	for x in a {
		t += x
	}
	return t
}

fn main() {
	println(total({
		'a': 1
	}) + total_arr([1]))
}
'@)
[IO.File]::WriteAllText("$tree/maploop_test.v", @'
module main

fn test_total() {
	assert total({
		'a': 1
		'b': 2
	}) == 3
}

fn test_total_arr() {
	assert total_arr([1, 2]) == 3
}
'@)
$spec = [ordered]@{
	test      = "$v test ."
	build     = "$v -check ."
	tree      = $tree
	work      = $work
	jobs      = 2
	source    = "$tree/maploop.v"
	changed_from = "$sp/maploop_empty.v"
	functions = @('total', 'total_arr')
}
[IO.File]::WriteAllText("$sp/maploop_empty.v", '')
$spec | ConvertTo-Json | Set-Content -Encoding utf8NoBOM "$sp/maploop_spec.json"
& $vprobe mutate "$sp/maploop_spec.json" 2>&1 | Select-String -Pattern 'loop sees|^#|survived|NOT APPLICABLE|INVALID'
"vprobe exit=$LASTEXITCODE"
