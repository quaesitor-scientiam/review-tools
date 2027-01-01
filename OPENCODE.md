# OpenCode support

This repo is a Claude Code plugin, but the same skills and detectors run under
OpenCode with two shims: a `skills` config entry and slash-command files. The
OpenCode portability edits to `skills/*/SKILL.md` (runtime-neutral tool names,
no Claude-only Workflow dependency) change no review rule and carry a
`no rule change` changelog entry; a rule change still needs its rev, because
the `require_code_review` gate watches `skills/` and `detectors/`.

## What you get

| OpenCode | Claude Code equivalent |
| --- | --- |
| `@vreview`, `@phase-r`, `@review-respond` (skills) | `/review-tools:vreview`, `/review-tools:phase-r`, `/review-tools:review-respond` |
| `@design-brief`, `@v-write`, `@adversarial-review`, `@advreview` (skills) | `/review-tools:<name>` via the plugin |
| `/vreview`, `/phase-r`, `/review-respond` (commands in `.opencode/commands/`) | same, invoked as `/review-tools:<name>` via the plugin |
| V runner `detectors/run_detectors.v` | same (the only runner in both runtimes; it needs no bash) |

`adversarial-review` and `advreview` stay discoverable through the `skills`
array. Step 3 of `adversarial-review` is a Claude Code Workflow script
(`export const meta`, `pipeline`, `parallel`), which OpenCode cannot run; the
skill defines a subagent fallback for harnesses without a Workflow tool (one
finder per lens, then refuters per candidate), and `advreview` falls back from
graphify to plain Grep and file reads when graphify is not installed (or to the
V MCP server's AST tools when the session has them).

`skills/code-review/` holds no `SKILL.md`, so it registers no skill — as in
Claude Code, it is content the `vreview` skill reads (the matrices).

## Install

Clone once; the plugin is loaded in place, so updates are `git pull`.

```sh
git clone https://github.com/quaesitor-scientiam/review-tools.git ~/repo/review-tools
```

Point OpenCode at the skills directory. In your global
`~/.config/opencode/opencode.json`:

```jsonc
{
  "$schema": "https://opencode.ai/config.json",
  "skills": [
    "<clone>/skills"
  ]
}
```

`<clone>` is the checkout path (forward slashes on Windows). Skill IDs come
from the directory names, so this exposes `vreview`, `phase-r`,
`review-respond`, `design-brief`, `v-write`, `adversarial-review`,
`advreview` and `reload-plugins` ([PLUGINS.md](PLUGINS.md)) to the `skill` tool and to `@skill` mentions.

Install the slash commands (OpenCode discovers commands from files, not from
the `skills` array). Either copy the shipped shims globally:

```sh
mkdir -p ~/.config/opencode/commands
cp <clone>/.opencode/commands/*.md ~/.config/opencode/commands/
```

or copy them per project into `<project>/.opencode/commands/`. Saving a file
takes effect without restarting OpenCode. Confirm registration against the
live server: `opencode api get /api/command` lists each shim by name with its
frontmatter description.

## Runtime path mapping

Skill text names `${CLAUDE_PLUGIN_ROOT}` — a substitution only Claude Code
performs. Under OpenCode it means the review-tools repo root: the checkout
holding `skills/`, `detectors/`, `probes/` and `reference/`. Resolve it from
the loaded skill's base directory (`skills/<name>/`, two levels up); never
hard-code a machine path in a shared file. The shipped command shims carry
this mapping in their templates so the agent has it before the skill loads.

Related consequences:

- Detectors are V programs (`detectors/detect_*.v`) run through
  `detectors/run_detectors.v`, which owns all git access and compiles each
  detector a run needs once into a cache, keyed by source and compiler, in the user's own cache
  folder (`~/.cache/review-tools-bin`, or under `XDG_CACHE_HOME`). From the target
  repo: `v run <clone>/detectors/run_detectors.v <files>`. The compiler is
  `$DETECT_V`, else `v` on `PATH`, else the target repo's own `./v`.
- The V runner needs no bash or WSL on Windows. The bash runner
  `skills/code-review/run_detectors.sh` is gone since 2026-11-30.
- `hooks/hooks.json` and `hooks/require_code_review.v` are Claude Code wiring
  only. There is no OpenCode commit gate in this repo; if you want a manual
  one, set `permissions` to `ask` on `shell` with a `git commit`/`git push`
  resource.

## Verify

Tested on OpenCode V2 (`opencode v2.0.21`; config uses V2 `permissions` with a
`shell` action — V1's `permission`/`bash` names do not apply):

- Skills: with `"skills": ["<clone>/skills"]` the server log shows
  `skills rescanned` from the repo path. The original run on OpenCode V2
  (`opencode v2.0.21`) loaded four skills; the list now has seven, and all
  seven are exposed in a current OpenCode session (`vreview`, `phase-r`,
  `review-respond`, `design-brief`, `v-write`, `adversarial-review`,
  `advreview`), each with folded `description:` frontmatter. The seven-skill
  list was not re-run against v2.0.21 specifically.
- Commands: `opencode api get /api/command` on the live server lists
  `vreview`, `phase-r` and `review-respond` with their frontmatter
  descriptions. Each template names the skill to load and forwards
  `$ARGUMENTS`; no full live `/vreview` review pass was run as part of this
  change.

```sh
cd <clone>
v run detectors/run_detectors.v --help
v run detectors/detect_lenient_parse.v \
  tests/detect_lenient_parse/known_bad/unguarded/parse.v ""
# expect exit 1 (UNGUARDED); the known_good twin exits 0
```

The full detector fixture suite (`v tests/run_fixtures.vsh`) needs `v` and `git`;
see `tests/README.md`. On Windows it leaves out the runner smoke test and says so.

## Why no skill edits

`CONTRIBUTING.md` defines a rev as one commit holding the rule, its reference
entry and its corpus rows together, and the commit gate blocks a commit that
touches `skills/` or `detectors/` without the matching page sync. OpenCode
support is not a rule, so it lives in new files only (`OPENCODE.md`,
`.opencode/commands/`) plus a README pointer — nothing the gate watches, and
nothing Claude Code renders differently.
