# AGENTS.md

Rules for an agent that changes this repository. The process for a change (branch, PR, rev, the
reference page, the corpus) is in [CONTRIBUTING.md](CONTRIBUTING.md); read it first.

## Scripts are `.vsh`

A script in this repository is a V script, `name.vsh`. That holds for a new script, for a probe
script committed under `reference/probes/rev<N>/`, and for a script in another language that is
being converted. Do not add a `.ps1`, `.sh`, `.bat` or `.py` script: the PR check refuses a file
with one of these endings (`v hooks/check_scripts.vsh .` after a commit).

The reason is that V is all a `.vsh` needs to run, on Windows, Linux and macOS, and the PR check
and the hooks already depend on V.

When you write one:

- Start programs with `os.exec([exe, arg, ...])` or `os.new_process`, with the arguments as a list,
  not with a command line in one string.
- A path the script needs is an option or an argument, not a constant that points into one
  machine's folders. A probe script may keep the path of its recorded run as the default.
- `v name.vsh` leaves a binary beside the script on Linux and macOS. Add its line to `.gitignore`,
  or the last step of the PR check fails for a script that check runs.
- To build a `.vsh` into a program without running it, use `v -skip-running -o <out> name.vsh`.
  Without that flag V runs the script once at build time.
- A probe script states one traced case and its two control rows in `// trace:` and
  `// controls:` comments at its top.

Two files are the exception and stay PowerShell: `hooks/check_powershell_parse.ps1` and
`hooks/check_ps1_file_parse.ps1`. They check PowerShell text with PowerShell's own parser.
