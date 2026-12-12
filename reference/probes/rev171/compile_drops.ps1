# Applies one clause drop at a time to a copy of a V file and runs `v -check` on the copy, printing
# OK or the first error line. Rows: the drops vprobe made before rev 171 (keyword taken) and after.
# Usage: compile_drops.ps1 -Vlang <vlang checkout> -Review <review-tools checkout> -V <v.exe>
# trace: row "file.c.v:112 old first" -> line 112 "	$if freestanding || syscalls {" loses
#   "$if freestanding || " -> "	syscalls {" -> v -check prints an error.
# controls: row "control: unchanged" must print OK; row "file.c.v:112 old first" must print an error.
param([string]$Vlang, [string]$Review, [string]$V)
$work = Join-Path ([IO.Path]::GetTempPath()) 'rev171_compile_drops'
New-Item -ItemType Directory -Force $work | Out-Null
$filec = Join-Path $Vlang 'vlib\os\file.c.v'
$vprobe = Join-Path $Review 'probes\vprobe.v'
$rows = @(
	@('control: unchanged', $filec, 112, '$if', '$if'),
	@('file.c.v:112 old first', $filec, 112, '$if freestanding || ', ''),
	@('file.c.v:112 new first', $filec, 112, 'freestanding || ', ''),
	@('file.c.v:112 second', $filec, 112, ' || syscalls', ''),
	@('file.c.v:127 old first', $filec, 127, '$if !freestanding && ', ''),
	@('file.c.v:127 new first', $filec, 127, '!freestanding && ', ''),
	@('file.c.v:127 second', $filec, 127, ' && !syscalls', ''),
	@('vprobe.v exit old first', $vprobe, 0, 'if survived > 0 || ', ''),
	@('vprobe.v exit new first', $vprobe, 0, 'survived > 0 || ', ''),
	@('vprobe.v exit old last', $vprobe, 0, ' || unstable_count > 0 { 1 } else { 0 }', ''),
	@('vprobe.v exit new last', $vprobe, 0, ' || unstable_count > 0', '')
)
foreach ($r in $rows) {
	$name, $src, $ln, $find, $rep = $r
	$lines = [IO.File]::ReadAllLines($src)
	if ($ln -eq 0) {
		# The exit line of cmd_mutate: found by its text, so the row survives line moves.
		$ln = 1 + [Array]::FindIndex($lines, [Predicate[string]]{ param($l) $l.Contains('return if survived > 0 || untested > 0 || unstable_count > 0') })
	}
	$before = $lines[$ln - 1]
	if (-not $before.Contains($find)) { "${name}: FIND NOT ON LINE ${ln}: $before"; continue }
	$lines[$ln - 1] = $before.Replace($find, $rep)
	$dir = Join-Path $work ([IO.Path]::GetFileNameWithoutExtension($src))
	if (Test-Path $dir) { Remove-Item -Recurse -Force $dir }
	if ($src -eq $filec) {
		# file.c.v is part of module os: check the whole module folder.
		Copy-Item -Recurse (Split-Path $src) $dir
		[IO.File]::WriteAllLines((Join-Path $dir 'file.c.v'), $lines)
		$target = $dir
		$flags = @('-shared', '-check')
	} else {
		New-Item -ItemType Directory -Force $dir | Out-Null
		$target = Join-Path $dir 'vprobe.v'
		[IO.File]::WriteAllLines($target, $lines)
		$flags = @('-check')
	}
	$out = & $V @flags $target 2>&1 | Out-String
	if ($LASTEXITCODE -eq 0) { "${name}: OK  [line ${ln}: $($lines[$ln - 1].Trim())]" } else {
		$err = ($out -split "`n" | Where-Object { $_ -match 'error:' } | Select-Object -First 1)
		"${name}: $($err.Trim() -replace '^.*?(\d+:\d+: error:)', '$1')  [line ${ln}: $($lines[$ln - 1].Trim())]"
	}
}
