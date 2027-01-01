# Add-on plugins

review-tools loads add-on plugins of its own: folders that add skills and detectors without a
change to this repository. One command, `tools/reload_plugins.vsh`, loads them for every running
Claude Code, Codex and OpenCode session at once, as Claude Code's `/reload-plugins` does for
Claude Code's own plugins.

## A plugin

One folder per plugin under `~/.review-tools/plugins/` (a plain folder or a git clone):

```text
~/.review-tools/plugins/my-checks/
  plugin.json                  {"name": "my-checks", "version": "1.0.0", "description": "..."}
  skills/hello/SKILL.md        optional, any number; other files beside SKILL.md are copied too
  detectors.json               optional: {"detect_my_thing": "*.v *.vsh"}
  detectors/detect_my_thing.v  one V program per entry of detectors.json
```

- `name` in `plugin.json` is the folder's name: lower-case letters, digits and single `-`.
  `version` and `description` are shown nowhere yet and may be left out.
- A skill folder's name follows the same rule. `SKILL.md` starts with a frontmatter block between
  two `---` lines, with a non-empty `description:` line in it (Codex refuses a skill without
  one). The copies are named `rt-<plugin>-<skill>`, and their `name:` line is set to that name, so
  the name has at most 64 characters.
- A detector has the contract of the built-in ones (`detect_x <file> <base_copy_or_empty>`, exit 0
  clean, 1 flagged; see `detectors/run_detectors.v`). It is one `.v` file: the build cache is keyed
  by that file only, so a change to another file it reads would not rebuild it. Its globs are base
  names with at most one `*`, split by spaces, as in the runner's manifest. A stem that is also a
  built-in detector's is not run, and the runner says so.

No links are allowed inside a plugin's skills, and hooks, MCP servers, agents and slash-command
files are not loaded.

## Reload

```sh
v run <checkout>/tools/reload_plugins.vsh [--plugins <folder>]
```

Or ask the agent of any session to run it: in Claude Code the skill is
`/review-tools:reload-plugins`, in OpenCode `@reload-plugins`. In Codex, ask its agent to run
the command above: a Codex install of review-tools, where a machine has one, is a copy that Codex
keeps in its own cache, and it has this skill only once it is refreshed from a checkout that does
(`$review-tools:codex-plugin-refresh` in Codex, run in a checkout of this repository).

A run, under the lock `~/.review-tools/reload.lock`:

| What | Where it goes | Who picks it up, without a restart |
| --- | --- | --- |
| each skill | `~/.claude/skills/rt-<plugin>-<skill>/` | Claude Code, which watches that folder, and OpenCode, which reads it |
| each skill | `$CODEX_HOME/skills/`, else `~/.codex/skills/`, same name | Codex, which watches that folder |
| the detectors | `~/.review-tools/plugins.json` | `run_detectors.v`, at its next run |

To use a copy, name it in the harness's own way: `/rt-<plugin>-<skill>` in Claude Code,
`$rt-<plugin>-<skill>` in Codex, where typing `$` opens the skill picker that lists the copies,
and `@rt-<plugin>-<skill>` in OpenCode (from its docs; not tried).

`REVIEW_TOOLS_PLUGINS_FILE`, when set and not empty, names another file for the detector list,
for both the reload and the runner. The fixture suite (`tests/run_fixtures.vsh`) sets it to a path
with no file, so that your plugin detectors do not change the counts its smoke checks expect.

Each copy holds a marker file, `.review-tools-plugin`. A run removes a copy with the marker whose
skill is gone, and never touches a folder without it: a folder of a copy's name without the marker
is refused and left as it is. A plugin with any problem is refused as a whole, and what an earlier
run installed for it stays. The script's header lists every exit code.

Where each harness looks, from its documentation: Claude Code picks up a change under
`~/.claude/skills/` "within the current session" ([skills](https://code.claude.com/docs/en/skills.md));
OpenCode reads `~/.claude/skills` as a compatibility folder ([skills](https://opencode.ai/docs/skills.md));
Codex reads `$CODEX_HOME/skills` and clears its skill cache when a file there changes
(`codex-rs/app-server/src/skills_watcher.rs` in openai/codex). `~/.agents/skills` is not used:
OpenCode reads it as well as `~/.claude/skills` and would list each skill twice.

Run on Windows (2027-01-01): a running Claude Code session listed a new copy about 15 s after a
reload. A running OpenCode 2.7.0 server (`opencode serve`, asked through `GET /api/skill`) listed a
new copy, a changed description and body, and the removal of a copy, each within 6 s of the reload.
Codex desktop (app-server 0.174.0) listed a new copy in its `$` picker and answered from it when it
was mentioned as `$rt-hello-ping`; that was after a restart of the app. Its log shows the daemon
that was already running clearing its skill cache and listing the skills again in the same second
as the reload, and a Codex app-server asked for `skills/list` returned the copy as a user skill,
enabled. A thread left open across a reload was not asked.

On Windows a virus scanner or indexer can hold a file open for a moment after it changes, and a
rename of it, over it or of the folder around it is then denied. The reload tries each such rename
again for about a second before it reports the failure.

## Tests

`v tests/reload_plugins/run.vsh` runs the cases against a scratch home folder.
