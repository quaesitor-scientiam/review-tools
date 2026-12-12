# survivor_probe: for the unmutated vprobe.v and each surviving mutant, print what
# clause_drops and top_clause_drops return for a set of lines, and diff each mutant's
# output with the unmutated one.
# trace: for mutant m11, $edits = @{1751 = 'if true {'}; line 1751 of the copy at
#   $dir\probes\vprobe.v ('	if !lead {') becomes '	if true {'; the probe test writes to
#   $env:PROBE_OUT = $dir\out.txt; $out['m11'] holds that file's text.
# controls: base vs base-rerun must be identical (must pass); m11 must differ on the line
#   "	|| s == 'a = b' && t" (must fail), since s then moves to inside the string.
param([string[]]$only = @())
$ErrorActionPreference = 'Stop'
$v = 'S:\repo\vlang-wt\os-survivor-tests\v.exe'
$env:V_C_ERROR_BUG_REPORT_DISABLED = '1'
$root = 'S:\repo\review-tools\.claude\worktrees\vprobe-comptime-clause-drop-ea4049'
$sp = 'S:\temp\claude\s\745065725837\scratchpad\survivors'
$mutants = [ordered]@{
	'base'  = @{}
	'base2' = @{}
	'm11'   = @{ 1751 = "`tif true {" }
	'm6'    = @{ 1745 = "`tif code.starts_with('//') {" }
	'm14'   = @{ 1752 = "`t`tfor word in ['} else if ', '} \`$else \`$if ', 'return ', 'if ', '\`$if ', 'for ', 'assert '].reverse() {" }
	'm19'   = @{ 1767 = "`t`tfor word in ['if ', '\`$if '].reverse() {" }
	'm30'   = @{ 1798 = "`t`t} else if depth == 0 && i + 4 <= e && line[i..i + 4] in [' && ', ' || '] {" }
}
$probe = @'
module main

import os

const probe_lines = ['', '   ', '	// c', '	|| a', "	|| s == 'a = b' && t", '	&& c || d',
	'	if  && b {', '	if a ||  b {', '	x := if a || b { 1 } else { 2 }', '	} else if a && b {',
	'	\$if a || b {', '	} \$else \$if a && b {', '	return a || b', '	return \$if a || b { 1 } \$else { 2 }',
	'	assert a && b, "m"', '	for a && b {', '	x = a || b', "	if s == ' = ' || t {",
	"	x := f(a || b) && c", '	if a && (b || c) {']

fn test_probe() {
	mut out := []string{}
	for l in probe_lines {
		d, s, e := top_clause_drops(l)
		out << '[${l}] =>${clause_drops(l)} | top ${d} ${s} ${e}'
	}
	os.write_file(os.getenv('PROBE_OUT'), out.join('\n') + '\n')!
}
'@
$out = [ordered]@{}
foreach ($name in $mutants.Keys) {
	if ($only.Count -gt 0 -and $name -notin $only -and $name -ne 'base') { continue }
	$dir = Join-Path $sp $name
	if (Test-Path $dir) { Remove-Item -Recurse -Force $dir }
	New-Item -ItemType Directory -Force (Join-Path $dir 'probes') | Out-Null
	Copy-Item (Join-Path $root 'probes\vprobe.v') (Join-Path $dir 'probes\vprobe.v')
	$lines = [IO.File]::ReadAllText((Join-Path $dir 'probes\vprobe.v')) -split "`n"
	foreach ($ln in $mutants[$name].Keys) {
		$old = $lines[$ln - 1]
		$lines[$ln - 1] = $mutants[$name][$ln]
		"${name} line ${ln}: [$old] -> [$($lines[$ln - 1])]"
	}
	[IO.File]::WriteAllText((Join-Path $dir 'probes\vprobe.v'), ($lines -join "`n"))
	[IO.File]::WriteAllText((Join-Path $dir 'probes\zz_probe_test.v'), $probe)
	$env:PROBE_OUT = Join-Path $dir 'out.txt'
	$r = & $v test (Join-Path $dir 'probes\zz_probe_test.v') 2>&1
	if ($LASTEXITCODE -ne 0) { "${name}: v test exit $LASTEXITCODE"; $r | Select-Object -Last 15; continue }
	$out[$name] = [IO.File]::ReadAllText($env:PROBE_OUT)
}
"--- base output"
$out['base']
foreach ($name in $out.Keys) {
	if ($name -eq 'base') { continue }
	$a = $out['base'] -split "`n"; $b = $out[$name] -split "`n"
	$diff = for ($i = 0; $i -lt $a.Count; $i++) { if ($a[$i] -ne $b[$i]) { "  base: $($a[$i])"; "  ${name}: $($b[$i])" } }
	if ($diff) { "--- ${name}: DIFFERS"; $diff } else { "--- ${name}: identical" }
}
