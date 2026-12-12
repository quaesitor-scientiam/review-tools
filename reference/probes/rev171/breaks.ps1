# Copies probes/ per break, applies one deliberate break to vprobe.v, runs the mutant tests and
# prints the first failing assertion, so each break names the test line that catches it.
# trace: break "none" -> $find='' so the copy is unchanged; v test passes -> "none: PASS".
# trace: break "no-dollar-if" -> "'\$if ', 'for '" becomes "'for '"; the `$if a || b {` assertion fails.
# controls: "none" must PASS; "no-dollar-if" must FAIL at the `$if a || b` assertion.
# Usage: breaks.ps1 -Probes <review-tools>\probes -V <v.exe>
param([string]$Probes, [string]$V)
$breaks = @(
	@('none', '', ''),
	@('no-dollar-if', "'\`$if ', 'for '", "'for '"),
	@('no-else-dollar-if', "'} \`$else \`$if ', ", ''),
	@('no-skip-after-return', "for word in ['if ', '\`$if '] {", "for word in (if code.starts_with('return ') { []string{} } else { ['if ', '\`$if '] }) {"),
	@('inline-skip-plain-if-only', "for word in ['if ', '\`$if '] {", "for word in ['if '] {")
)
foreach ($b in $breaks) {
	$name, $find, $rep = $b
	$dir = Join-Path ([IO.Path]::GetTempPath()) "rev171_break_$name"
	if (Test-Path $dir) { Remove-Item -Recurse -Force $dir }
	Copy-Item -Recurse $Probes $dir
	$f = Join-Path $dir 'vprobe.v'
	$text = [IO.File]::ReadAllText($f)
	if ($find -ne '') {
		if (-not $text.Contains($find)) { "${name}: FIND NOT IN FILE"; continue }
		$text = $text.Replace($find, $rep)
		[IO.File]::WriteAllText($f, $text)
	}
	$out = & $V test (Join-Path $dir 'vprobe_mutants_test.v') 2>&1 | Out-String
	if ($LASTEXITCODE -eq 0) { "${name}: PASS" } else {
		$lines = $out -split "`n"
		$i = [Array]::FindIndex($lines, [Predicate[string]]{ param($l) $l -match '^\s*> assert' })
		"${name}: FAIL $(if ($i -ge 0) { $lines[$i].Trim() } else { ($lines | Select-Object -Last 3) -join ' | ' })"
	}
}
