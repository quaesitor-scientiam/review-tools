# review-tools

The vlang code-review tooling, moved out of per-checkout `.claude/` directories
into one git repository so it runs identically on Windows (PowerShell / git-bash),
WSL and macOS. Git is the sync mechanism; nothing is copied by hand.

## What is here

| Path | Contents |
| --- | --- |
| `skills/vreview/` | The `/vreview` review process (SKILL.md) |
| `skills/code-review/` | H2/QUIC conformance matrices, `rfc-texts/`. The shell detectors were retired once their V ports passed the same fixtures, and the bash runner `run_detectors.sh` on 2026-11-30: from the checkout under review, run `v run <this repo>/detectors/run_detectors.v` |
| `skills/phase-r/`, `skills/review-respond/`, `skills/adversarial-review/`, `skills/advreview/` | Companion skills (see below) |
| `skills/v-write/`, `skills/design-brief/` | Write-time skills, used before the code exists: the V write-time sheet (with the programs behind each fact in `vfacts/`) and the one-page design brief (see below) |
| `detectors/` | The detectors, one V program each (`detect_*.v`, same `<file> <base_copy_or_empty>` contract), and `run_detectors.v`, the batch runner: computes targets and base revision with git, compiles the detectors a run needs once into a cache in the user's own cache folder (`~/.cache/review-tools-bin`), keyed by each detector's source and the compiler, dispatches by a basename manifest. No bash needed |
| `probes/` | `vprobe.v`, the executed probes `/vreview` hard rule 4 requires: `matrix` (base build against head build per place, kind of object and account), `race` (several copies of a command at once), `mutate` (one test run per one-line mutant, generated for the functions that changed; with `tree`, in several copies of the tree at once, with a journal a stopped run resumes from), `trace` (which inputs each caller of a function is tested with), `siblings` (which sites of one situation lack a call another site gained) and `faults` (one system call made to fail with each error code, per build, on Linux). The file's header describes the spec |
| `hooks/` | `hooks.json` (plugin hook wiring), `require_code_review.v` (the commit gate; with `--mark` it records a review's marker), `require_trace.v` (blocks writing a scratchpad script that lacks a `trace:` or a `controls:` line), `check_reference.vsh` (the page and corpus check; the gate starts it for a commit in this repository, and the PR check runs it too), `build_trace.vsh` (builds those three into `bin/` at session start), `check_pr_rev.vsh` (the rev a PR takes; run by the PR check), `check_scripts.vsh` (no script in another language than V; run by the PR check), `check_powershell_parse.ps1`, `check_ps1_file_parse.ps1` (reference copies, wired globally) |
| `reference/` | `code-review-reference.html` quick reference, its `code-review-misses-data.js` table data, and the `code-review-misses.md` narrative corpus |
| `tools/` | `review_cost.v`: what `/vreview` and `/adversarial-review` runs cost, read from Claude Code session transcripts (see below). `install_answer_rules.vsh`: puts the answer rules of `global/` into a machine's `~/.claude/CLAUDE.md` (see below). `pr_comments.vsh`: runs the detectors on a GitHub pull request and posts what they find as comments on its lines (see below). `reload_plugins.vsh`: loads the add-on plugins of `~/.review-tools/plugins` into running Claude Code, Codex and OpenCode sessions ([PLUGINS.md](PLUGINS.md)) |
| `global/` | `answer-rules.md`, the standing rules for what follows a skeptical review ("a weakness you list is work to do") and for a script before it runs ("no assumed meanings", which `hooks/require_trace.v` enforces), and `answer-format.md`, the Answer Format block they belong under. `write-time-rules.md`, the section that tells a session to write a design brief before a change that adds behaviour and to load the V write-time sheet before editing a `.v` file. One copy here, installed per machine |

## The answer rules on every machine

`~/.claude/CLAUDE.md` is per machine and nothing syncs it, so the rules that apply to every
answer in every project live here as `global/answer-rules.md`. On a machine that does not have
them yet (after `git pull`):

```sh
v run tools/install_answer_rules.vsh
```

It inserts the rules at the end of the file's Answer Format section (a heading of any level or
letter case), or creates the file. A file with no such heading gets the rules appended, with the
Answer Format block in front of them unless the words "skeptical review" show that the format
is already there under another heading. It changes nothing when the rules are already there,
and its first words say which of these it did. A changed file is first copied to
`~/.claude/CLAUDE.md.bak-answer-rules`. To change a rule, edit `global/answer-rules.md` and the
machine's own file together: the script does not update a section that is already installed.
A target that is a link is followed on Linux and macOS when this account made the link, and
refused otherwise; on Windows every link is refused, so name the file it leads to.

The same run appends the section of `global/write-time-rules.md` ("Before writing code: design
brief, then the V write-time sheet") at the end of the file when no line holds that heading, and
says so on a second line. A file it creates gets the section in the same write. The backup
holds the file as it was before the run. It does not update a section that is already there.
Run one install at a time: nothing keeps two apart. Of two shell-script installs started
together on one file, one failed in 6 of 30 rounds; with the V program, run in WSL, none failed in 30 rounds
and every file was right, which shows the window is small, not that it is gone. A heading that stands only inside a code fence counts as there.

Its cases touch scratch files only, so on a system it has not run on yet (macOS, at the time of
writing) run them before the script: `v tests/install_answer_rules/run.vsh`.

## The skills

| Skill | Use it for |
| --- | --- |
| `/review-tools:vreview` | Reviewing your own change before every commit. Writes the marker the commit gate checks |
| `/review-tools:phase-r` | A bug someone else found: reproduce it on the unfixed code before fixing it |
| `/review-tools:review-respond <PR#> [review or comment] [owner/repo]` | One round of review on a PR, from a maintainer, another person or a bot such as Codex: fetch the findings (review bodies, inline comments and plain PR comments), check each against the code, reproduce each real bug with `/phase-r`, fix, run `/vreview`, commit, push to your fork, and reply where each finding was posted. Replaced `/codex-respond` on 2026-11-14 |
| `/review-tools:design-brief` | Before the first edit of a change that adds behaviour: one page with the request, the smallest change, what is out of scope, the decisions that are the user's, and where each list came from. No source file is edited until the user approves it |
| `/review-tools:v-write` | Before writing or editing a `.v` file: twenty V language facts with a run program each, six structural defaults, and the loop for each function |
| `/review-tools:adversarial-review` | A multi-agent pass that tries to break a finished change; run it only with the user's go-ahead |
| `/review-tools:advreview [target]` | `/adversarial-review` run as cheaply as it can be: the fewest agents, each told to use graphify, and a token usage report at the end. It still asks before each round |
| `/review-tools:reload-plugins` | After adding, changing or removing an add-on plugin: makes its skills and detectors usable in every running session at once ([PLUGINS.md](PLUGINS.md)) |

### Bare names: `/vreview`, `/advreview` and the rest

The plugin's skills are named `review-tools:<name>`. To type `/vreview` instead, add a shortcut
skill of your own at `~/.claude/skills/<name>/SKILL.md` that holds no steps and only hands off
to the plugin skill:

```markdown
---
name: advreview
description: >
  Shortcut for /review-tools:advreview. This file holds no steps of its own; it only hands
  off to the plugin skill so there is one source of truth. Usage: /advreview [target]
disable-model-invocation: false
---

Do not work from this file. Immediately invoke the Skill tool with
`skill: "review-tools:advreview"` and `args: "$ARGUMENTS"` (omit `args` when
`$ARGUMENTS` is empty), then follow the loaded plugin skill exactly.

If `review-tools:advreview` is not available, stop and tell the user the
review-tools plugin is not loaded. Never fall back to an older copy of this skill.
```

For each other skill, replace every `advreview` in it with that skill's name (`vreview`,
`adversarial-review`, `phase-r`, `review-respond`). The shortcuts are not shipped by the plugin
and live on one machine only; a new machine needs its own. A running session can pick a new one
up by itself; if it does not show, run `/reload-plugins` or start a new session. A shortcut must
never hold a copy of a skill's rules: that was the old setup the plugin replaced (see
[MIGRATION.md](MIGRATION.md)).

`/luna-respond` was removed on 2026-11-14: it was a placeholder for a review service that was
never connected.

## Comments on a GitHub pull request

`v run tools/pr_comments.vsh [--post] <owner/repo#number | link>` runs the detectors on a pull
request of any GitHub repository, with no AI. It needs `git`, and `gh` logged in. Without `--post`
it prints the review and sends nothing. With it, it posts one review that neither approves nor asks
for changes.

Only one kind of row becomes a comment on a line: a doc comment that starts with another name than
its function. On 200 pull requests of vlang/vls, v, ui and gui (2026-12-19) that gave 11 rows on 8
of them, all of them mistakes; the other detectors' rows on added lines were mostly not, so the
summary counts them. A pull request with no such comment gets no review. The header of the script
says what else stops a post, and how a second run avoids posting a comment twice.

A comment goes on a line only where GitHub shows the diff, so a file too big for that is left out
and counted. Nothing of the pull request is run or checked out, except with `--declarations`.

With `--declarations <folder>` the summary also lists the declarations the pull request adds,
removes or changes. It runs `graphify pr <number>` in `<folder>`, which must be a clone of that
repository with a graph in graphify's store. This is the one option that does check the pull
request out: graphify fetches its head into a ref of the clone and makes two worktrees under
graphify's cache folder; it runs none of the pull request's code. The list is shown as code. When
it cannot be made (no graphify, a folder of another repository, a failure, a report of another
commit), the review still goes out and says so. A list alone does not make a review worth posting.

With `--findings <file>` it also posts the findings of a `/vreview` review of the pull request, from
the file that `/vreview --comment` writes. A confirmed finding becomes a comment on its line where
GitHub shows that line in the diff; plausible findings and the others are listed in the summary.
With no comment for a line, nothing is posted. A file for another commit than the pull request's
head is refused. `/vreview` only reads the code of a pull request from another repository, unless
you allow it to run it.

## What a review costs

`v run tools/review_cost.v [projects-dir] [--since YYYY-MM-DD] [--list] [--selftest]` reads
the session transcripts under `~/.claude/projects` (or the folder given) and prints one table. A
`/vreview` run lasts from the command or Skill call to the end of that turn, with the subagents
it started. A stop that a Stop hook blocks does not end the turn, and a command typed after an
interrupted run starts a new run. An `/adversarial-review` run is one Workflow run whose name,
summary or the first 400 characters of its script mention "adversarial", counted from the
subagent transcripts of that run; the main session's work around it is left out. Weighted cost
counts input 1, cache writes 1.25 (5 min) or 2 (1 h), cache reads 0.1 and output 5. `--list`
prints each adversarial run, and `--selftest` checks the counting on made-up transcripts.

On this machine, 2026-11-15 (all projects):

| | vreview | adversarial-review |
| --- | --- | --- |
| Runs found | 228 | 80 (70 since 2026-10-15) |
| Median model calls | 14 | 237 |
| Median output tokens | 17K | 159K |
| Median new input | 97K | 1.17M |
| Median weighted cost | 900K | 4.54M |
| Recent runs (2026-10-15+) | 655K median (140K to 4.31M) | 3.82M median (134K to 44.95M) |

A `/vreview` run that goes on to fix or commit in the same turn counts that work too, so its
figures run high.

## Changing the rules

See [CONTRIBUTING.md](CONTRIBUTING.md): a rev is the rule, its reference page entry and its
corpus rows in one commit, and the commit gate checks all three. Every change goes through a PR from
a worktree of its own, and `.github/workflows/check.yml` checks it there.

## Install and update

For a machine that does not have the plugin yet. It needs Claude Code and git. The plugin's two hooks
(`hooks/hooks.json`) are V programs that `v` builds when a session starts, and the detectors and
the probes are V programs too, so a V compiler has to be on `PATH`. Without one the
session-start hook cannot start (Claude Code records it as a failed hook), neither hook is built, and
Claude Code runs each command unchecked: commits are not gated. Bash is needed for the commit gate's cases, and off Windows the probe self-test needs `sh` for the programs its specs name; a commit inside review-tools itself no longer needs it. The skills themselves are text. The repository is public.

1. Clone it and install the plugin from the clone:

   ```sh
   git clone https://github.com/quaesitor-scientiam/review-tools.git
   claude plugin marketplace add ./review-tools
   claude plugin install review-tools@review-tools-local --scope user
   ```

   `claude plugin list` then shows `review-tools@review-tools-local` with the clone's folder
   after "Read from:". The plugin is loaded from the clone in place, so the folder has to stay.

2. From the clone, put the standing rules into this machine's `~/.claude/CLAUDE.md` (see "The
   answer rules on every machine" above for what the script does to a file that exists):

   ```sh
   v run tools/install_answer_rules.vsh
   ```

   On Windows it runs from PowerShell or Git Bash, and the default is the Windows home's file. In
   WSL the default is the WSL home's file, so give the Windows one as the argument:
   `v run tools/install_answer_rules.vsh /mnt/c/Users/<name>/.claude/CLAUDE.md`.

3. Start a new session. The skills are listed as `review-tools:<name>`.

To update: `git pull` in the clone, run the script of step 2 again (it adds only what is missing),
then start a new session or run `/reload-plugins`.

Not installed by these steps: the hook that checks the answer format (it stays in each machine's
own `~/.claude/settings.json`, see [MIGRATION.md](MIGRATION.md)), so on a new machine the rules of
step 2 are text that nothing enforces; and the bare-name shortcuts above.

Run on 2026-11-28, Windows 11: step 1 with a fresh clone and an empty Claude Code config folder,
and the script of step 2 on scratch files, from PowerShell and from WSL (its V form, 2026-11-29). Step 3
was not run in that config folder; the names are as a session shows them on the machine this was
written on, which was installed the same way. Not tried: a machine with no V.

[MIGRATION.md](MIGRATION.md) has what the plugin replaced. Run the detector fixture suite with `v tests/run_fixtures.vsh` (see `tests/README.md`). Run the
probe self-test with `v tests/vprobe/run.vsh [path/to/v]`, and its root-mode cases as root on
Linux or WSL with `v tests/vprobe/run.vsh --root <account> [path/to/v]`.

For OpenCode (skills + `/vreview` slash commands, no Claude Code needed),
see [OPENCODE.md](OPENCODE.md).

## History

The first commit is a verbatim copy of the canonical files as of 2026-10-18:
`C:\Users\john3\.claude\skills\{vreview,code-review,phase-r,codex-respond,luna-respond,adversarial-review}`,
`S:\repo\vlang\.claude\hooks\`, `C:\Users\john3\.claude\hooks\check_*.ps1` and
`S:\Code Review\`. The HTML reference was at rev 66.

Later commits (in order): fixture suite (`tests/`), Claude Code plugin packaging
(`.claude-plugin/`), retirement of `sync_skills.sh`, runner-owns-git rewrite of
`run_detectors.sh` (deleted on 2026-11-30), and the port of detectors to V (`detectors/*.v`).

## License

MIT; see [LICENSE](LICENSE). The RFC texts in `skills/code-review/rfc-texts/` are
copies of IETF documents and keep their own terms (the IETF Trust's Legal Provisions,
<https://trustee.ietf.org/license-info>); the MIT license does not cover them.
