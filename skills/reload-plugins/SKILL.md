---
name: reload-plugins
description: >
  Load or reload the add-on plugins of review-tools (~/.review-tools/plugins) so that this
  session and every other running Claude Code, Codex or OpenCode session can use their skills
  and detectors at once. Use after adding, changing or removing an add-on plugin, or when asked
  to reload review-tools plugins. Usage: in Claude Code /review-tools:reload-plugins (not the
  built-in /reload-plugins, which reloads Claude Code's own plugins); in OpenCode
  @reload-plugins.
---

# Reload the add-on plugins

The format of an add-on plugin, and what a reload does, are in `PLUGINS.md` at the root of the
review-tools checkout.

1. Find the checkout: in Claude Code it is `${CLAUDE_PLUGIN_ROOT}`. In Codex or OpenCode it is
   the folder of the clone that holds this skill (two folders above this file).
2. Run, with the PowerShell or shell tool of the session:

   ```sh
   v run "<checkout>/tools/reload_plugins.vsh"
   ```

   Pass `--plugins <folder>` only when the user names another plugins folder. Never run two at
   once yourself; the script waits for a run that another session started.
3. Report its `Reloaded:` line, and each `reload_plugins:` line from stderr as it stands. Exit 1
   means a plugin was refused, a copy failed, or the detector list could not be written (on
   Windows, a detector run reading it at that moment is enough: run the reload again). What a
   refused plugin had before stays installed, and the line says why. Exit 2 means nothing was
   changed.
4. Tell the user the names the skills now have: `rt-<plugin>-<skill>`. They can be used in this
   session now. In Claude Code, if a new skill is not listed yet, the user can type
   `/reload-skills`; Claude Code's own `/reload-plugins` is not needed for these copies. Plugin
   detectors run in the next `run_detectors.v` run, with no further step.

Do not edit, move or delete folders under `~/.claude/skills` or `~/.codex/skills` by hand to
"help" the reload: the script removes only copies it made, and a folder of the same name that it
did not make is refused, not replaced.
