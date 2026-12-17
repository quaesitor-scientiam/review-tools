# rev 180 claims

Three V scripts, each run with the `vnew` of vlang/v `538b4c3a12`, on Windows 11 and, for the first
two, with the same files in Ubuntu WSL:

- `quote_split.vsh` prints what `os.quoted_path` and `os.split_args` leave of each path. Control:
  `plain` is kept on both systems.
- `makefile_line.vsh` runs a makefile line whose program PATH has and then does not have. Control:
  `name on PATH` prints `step ran`.
- `vself_share.vsh` (Windows only) runs the bootstrap route of `v self` of base `ca859b4d0c` and of
  head `538b4c3a12`, with PATH set to one folder at a time. A run that ends at `gcc` got past the
  PowerShell step. `local-winps` is the folder of `powershell.exe`, `unc-winps` the same folder
  through the share `\\localhost\C$`, `unc-pwsh` the folder of `pwsh.exe` through that share, and
  `empty` an empty folder. Controls: `local-winps` gets past the step in both trees, `empty` in
  neither.

The first two are in `output_windows.txt` and `output_wsl.txt`, the third in `output_vself.txt`.

| Claim (where) | Stands | Output line |
| --- | --- | --- |
| On Windows `os.split_args` drops one of the two backslashes a quoted share path starts with (SKILL.md A, corpus, page) | yes | `output_windows.txt`: `share: CHANGED` |
| The long form changes too; a space, an apostrophe, letters outside ASCII, a drive root and forward slashes are kept (SKILL.md A lists them as shapes) | yes | `output_windows.txt`: `long form: CHANGED`, the others `kept` |
| On Linux no shape changes (no rule says so) | yes | `output_wsl.txt`: every line `kept` |
| Base started a PowerShell on a share and head did not (SKILL.md A, corpus, changelog) | yes | `output_vself.txt`: `unc-winps` ends at `gcc` on base, at code 3 on head |
| A makefile line fails when its program is not on PATH (SKILL.md C, corpus, changelog) | yes | `output_windows.txt`, `output_wsl.txt`: `name not on PATH: exit 2` |
| `GNUmakefile` starts `powershell` by name for `vc_compat_uint.ps1` (SKILL.md C, corpus, page) | yes | read in vlang/v `538b4c3a12`, line 287; the real `make` was not run |
