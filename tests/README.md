# Detector fixture suite

`run_fixtures.vsh` is the Phase-R gate for every `detect_*.v` in
`detectors/`: a detector only counts as working if it exits 1 on a
known-bad input and 0 on a known-good one. Replacing a detector with a no-op
makes the suite fail.

## Layout

```
tests/<detector-name>/known_bad/<case>/...   expected exit 1
tests/<detector-name>/known_good/<case>/...  expected exit 0
```

A case directory is a miniature working tree. The runner `cd`s into it and runs
the detector with each regular file in the case as an argument (sorted, relative
paths). A single-file case also gets a second argument, mirroring the
`<file> <base_copy_or_empty>` contract of `detectors/run_detectors.v`: the empty string
for known_bad, and for known_good a decoy (the detector's first known_bad file),
so a detector that scans `$2` as a target fails its known_good case. Detectors whose
target path is hardcoded (e.g. `vlib/net/http/h2_server.v`) get the file at that relative path inside the case and an empty `args` file.

Control files inside a case (all optional):

| File | Meaning |
| --- | --- |
| `args` | one argument per line; an empty file means no arguments |
| `needs_git` | build a throwaway repo: `master` has an empty baseline commit, `feature` adds the case files (for detectors that call `git merge-base`/`diff`/`show`) |
| `expect_rc` | override the expected exit code |
| `expect_out` | pattern that some line of the output must match (known_bad) / that no line may match (known_good); for enumerate-and-verify tools that always exit 0. V's `regex.pcre` reads it, one line at a time; a POSIX class such as `[[:space:]]` fails the case, because that module reads it as no match |
| `expect_stdout`, `expect_stderr` | the same as `expect_out`, read on the detector's stdout alone and its stderr alone |

## Running

```
v tests/run_fixtures.vsh                      # everything + coverage check
v tests/run_fixtures.vsh detect_lenient_parse # one detector
```

`VERBOSE=1` in the environment prints the passing cases too. It needs `v` and `git`, and no
bash. On Linux and macOS it runs everything; the runner smoke test there also needs `sh`,
`mkfifo`, and `ls`, `cut` and `basename` for the scripts it plants. On Windows it runs the detector cases and the two checks of the next paragraph, and
prints that the runner smoke test is left out: its cases plant shell scripts and use links, a
FIFO and file modes. (Until 2026-12-01 this was the bash script `run_fixtures.sh`.)

With no arguments the runner also fails for any detector on disk that has neither a
`tests/<name>/` directory nor a row in `UNFIXTURED.md`, so a new detector cannot be
added without a fixture or a written reason; for any detector that calls `git`
(the runner owns all git access); and it runs a smoke test of `detectors/run_detectors.v`
itself on throwaway repos (no-arg change detection, `--at <rev>`, path
normalisation; and for rev 120, `.md` files changed on the branch and in the
working tree that must reach the claims detector with their base copies, a changed
file of another kind that no-arg mode leaves out, `--at` with two targets, and
`--base`). It also checks that `--base` chooses the targets and that a revision it cannot
use ends the run. Since rev 122 it also covers the `--only`, `--base=` and `--at=` forms,
the sibling files `--at` extracts, a missing named target and one no detector takes,
the base when there is no `master` (`main`, then `origin/HEAD`), a cold cache that
builds only the needed detector, builds planted in the shared temp folder (never
run), the private per-run folder (mode 0700, random name), and its removal after
every run, flagged and failed ones included. Since rev 129 it also runs `--at` with a
relative temp folder and with one spelled with `..` after a link, and runs a copy of
review-tools and then the checkout with one build cache: each must use its own detectors.
Since rev 131 it also runs with compilers of different content (a build is reused only with one
of the same content, whatever path names it), ones that cannot be read (missing, a folder, a
FIFO), the compiler order (`DETECT_V`, then `v` on `PATH`, then the target repo's own), a
relative `DETECT_V` from a folder below the repo root, a PATH without `sha256sum` (and without
`shasum` too), and a copy with a detector that
does not compile and one whose source is gone: both are named and the run exits 2, as for a
detector that ends in any way but exit 0 or 1.
Since 2026-12-19 it also runs detectors that do not end, with `--limit 1`: each is ended and
named, the others still run, and a program it started that holds the output open is not waited for.
A detector that closes its output and runs on is ended too, and one that cannot be started counts as
ended in error. `detect_cited_sections` must read a paragraph of 650 KB, and one with 9000 sections,
within 20 seconds each, and `detect_sibling_arms` a file where 24000 lines hold its pattern.
Since rev 132 it also runs with an empty `TMPDIR`, which must mean /tmp: on macOS the runner reads
`TMPDIR` itself, since V's `os.temp_dir()` there is always /tmp. Two more cases start it from
a subfolder with a relative `TMPDIR`, which is read from that subfolder. vprobe's self-test
has the `..` case and the empty case too.
Before the two no-`master` cases it checks that each of their repos is on `feature` with nothing
uncommitted.
`v tests/run_fixtures.vsh` with `FIXTURE_SMOKE_ONLY=1` in the environment runs everything but
the per-detector cases, for a mutation run over `run_detectors.v`. The PR check also runs it
that way as root, where the case of a compiler without read permission is left out, and as a user
id above 2^31, which V reads as negative and which is not root.

A run with no arguments also checks, on every platform, how the environment of the programs it
starts is made (`env_names`): on Windows a variable it removes or sets is left in no other
spelling, and elsewhere another spelling is a variable of its own and is kept. A passing row of
it is not counted.

A run with no arguments also counts the passing rows of its platform's runner checks. When none of
them failed and the number is not `windows_rows` (on Windows) or `unix_rows` (elsewhere, one fewer
for root), as when the checks end early, the run fails with `runner-smoke/rows`. A change that adds
or removes a row changes that constant in `run_fixtures.vsh`, and the numbers in `missing_rows` of
the fixture suite, where root has its own.

Every detector is a V program in `detectors/<name>.v`, compiled once per run
(cases are labelled `[v]`). The compiler is `$DETECT_V` or `v` on PATH; without
one the `[v]` cases are skipped. The runner smoke test exercises the compiled
`run_detectors.v`; without a compiler, or when the runner does not compile, it fails.

## The fixture suite's own cases

`v tests/fixture_suite/run.vsh` copies `run_fixtures.vsh` into scratch trees of tiny detectors
whose right verdict is known, and checks the exact line and exit code the suite gives for each: a
detector that never flags, one that always does, one that panics, hangs, scans its second
argument, does not compile or calls git, a detector with no fixture and one with no known_bad
case, each control file, a pattern with a POSIX class, the order of the cases, the lines shown
under a failed case, `FIXTURE_WORK` and `DETECT_V`. On Linux and macOS it also runs the suite
with 40 open files allowed, and the
runner smoke checks against a runner that does not compile and against two stand-ins that give
wrong answers. It counts the rows of `env_names` and checks that they come after the
smoke checks. On every platform it also plants an early return in the runner checks and expects the
suite to fail on their row count alone. The case of a machine with no compiler is left out where git
lies in a folder that also holds `v`. It prints what it left out. Its first two cases are controls,
and it stops when one is wrong. It needs `v` and `git`, and no bash; on Linux and macOS also
`mkfifo` and `sh`.

## Writing a fixture

Read the detector's header comment for the exact pattern it greps. The known_bad
case should be the smallest V file that trips that pattern; the known_good case
should be the same file with the bug fixed the way the detector expects (the cap,
the guard, the `.clone()`), not a file the detector cannot see at all. A
known_good that is merely "unrelated code" proves nothing about the fix path.

## The probe self-test

`v tests/vprobe/run.vsh [path/to/v]` builds `probes/vprobe.v` and runs each of its six
commands on inputs whose right answer is known: a mutant a helper kills, a flaky test, a test that
fails whenever its source file is edited, a hang, a crash, the mutants generated for the functions
that changed since a base file, a held-open window, a line one copy prints about a tree that is
not there, a per-caller gap, a check one sibling site has and the other lacks. Since rev 129 it
also checks the work folder vprobe makes when a spec names none, for `matrix` and `asm`: mode
700, a random part in its name, a folder or link planted at the old name `vprobe_<pid>` left
alone, and the folder gone after a run and after a failed one. It also checks that a spec with
`prepare` starts every cell from a copy of that tree. The kinds that need root (another account's
file, folder or link) are not run by it.

`v tests/vprobe/run.vsh --root <account> [path/to/v]`, run as root, runs a matrix spec in root
mode with `<account>` as its `user`, and checks what only root mode does:

- the account's commands run with its own ids;
- the tree, down to the file outside the place, and every folder object with the file in it, are
  handed to their owner;
- every kind, the other account's and root's included, is placed and run.

The other cases cannot run as root, since their specs have no `user`. The PR check runs the
script both ways: without `--root`, and with it as root, with the account of its other steps.

Every case states the line the probe must print and its exit code, so a probe that gives the wrong
verdict, or ends "nothing flagged" for something it did not run, fails. Its first cases are
controls, and it stops when one is wrong: of its own runner (a program that is not there gives
127, one that outlasts its limit is ended and gives 124), then a probe run that must end clean
and one that must flag. The programs its specs name are shell scripts, copied
from `tests/vprobe/data/`, since vprobe runs every spec command through a shell: on Linux, WSL
and macOS the script needs `sh`, `timeout`, `pgrep` and `pkill` beside `v`. On Windows it runs
the cases that start no shell (the mutant lists, the sibling sites, and tests that are red before
any mutant) and prints that the others are left out. (Until 2026-12-02 these were the bash
scripts `selftest.sh`, `root_selftest.sh` and `checks.sh`.) It is separate from
`run_fixtures.vsh`, which covers the detectors only.

## The answer-rules installer

`v tests/install_answer_rules/run.vsh` builds `tools/install_answer_rules.vsh` and runs it against
scratch files, one case per kind of target (no file, an Answer Format section in each position and
spelling, a format under another heading, a code fence, CRLF lines, a link, a folder, a file that
cannot be written or read), and compares each result byte for byte. It first points the home
folder of its own process at a scratch folder, so an installer started with no target cannot
reach the real file. Run as root on Linux it also covers a link that another account made. It
needs only V and exits 1 when a check fails.

## The pull request comments

`v tests/pr_comments/run.vsh` builds `tools/pr_comments.vsh` and runs it on a made-up pull request.
Nothing reaches GitHub: a small program named `gh`, first on `PATH`, answers from files and keeps
the review it is sent, and git reads `https://github.com/` from a scratch folder. The detectors are
the real ones. The cases cover the preview, the review that is posted, a second run, everything that
must stop a post, odd file names, wrong arguments and the limit of 25 comments, and the findings
files of `/vreview`: where each finding goes, a second run, text that would ping someone, and the
files that must stop a run.

## The commit gate

`v tests/require_code_review/run.vsh` runs the built gate (`bin/require_code_review.exe`, from
`hooks/require_code_review.v`) on payloads for a commit or a push, in repositories it makes under the
temp folder: plain ones, a clone of this repository that stands for the plugin, a work tree of each,
and a copy of the plugin with no git. It covers which commands are gated, which checkout a command
commits to (every folder command, and every way to write the path), the marker for each kind of
diff, the format check, the closing keywords, the page check, and `--mark`. Markers are written by
the shell pipeline, so the gate's fingerprint is compared with the system's own; it therefore needs
bash (on Windows it finds Git's). Its first two cases are controls, and it stops when one is wrong.

## The rev check

`v tests/check_pr_rev/run.vsh` runs `hooks/check_pr_rev.vsh` on scratch repositories, one per way a
PR can stand to `main`: no rev, the next one, a skipped, lower or taken one, titles that do not
match, a page with no rev or a rev written with a zero in front, and missing arguments. Its first
two cases are controls, and it stops when one is wrong. It needs `v` and `git`, and no bash.

## The script check

`v tests/check_scripts/run.vsh` runs `hooks/check_scripts.vsh` on scratch repositories that hold a
file of each refused ending, names that only look like one, the two PowerShell hooks that stay, a
file not committed or removed, and on missing arguments. Its first two cases are controls, and it
stops when one is wrong. It needs `v` and `git`, and no bash.

## The reference check

`v tests/check_reference/run.vsh` runs `hooks/check_reference.vsh` on scratch repositories that
start in step, each with one thing changed: the rev a skill names or the one given, the page's
subtitle, changelog entry and item, a `$` and a digit in a skill, corpus rows in one copy or with
the wrong number of cells (uncommitted, and committed against an upstream), and the arguments.
The cases of what node finds run when node is on `PATH`; the case of a machine with no node is
left out on Windows. It prints what it left out. Its first two cases are controls, and it stops
when one is wrong. It needs `v` and `git`, and no bash.
