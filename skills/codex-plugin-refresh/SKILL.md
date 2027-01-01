---
name: codex-plugin-refresh
description: >
  Refresh the installed review-tools Codex plugin from the current repo's
  committed state after a pull or commit when Codex still has an older cache.
disable-model-invocation: false
---

# Refresh the Codex plugin

This refreshes the local Codex plugin from the current Git checkout. It exports
`HEAD` without Git metadata, then points the local marketplace at that export.
Codex copies plugins into its cache, so editing the repo alone does not update an
installed plugin.

## Steps

1. Find the repository root with `git rev-parse --show-toplevel`. Stop if the
   command fails or the root does not contain `.codex-plugin/plugin.json` and
   `.agents/plugins/marketplace.json`.
2. Check `git status --short`. This skill packages committed `HEAD` only. Tell
   the user if the checkout has changes that are not committed, since they will
   not be included. Ask whether to export `HEAD` or wait for the changes to be
   committed. Do not copy arbitrary untracked files into the plugin.
3. Make a new, empty export directory under
   `$CODEX_HOME/plugins/sources/` (`$HOME/.codex` when `CODEX_HOME` is unset).
   Include a short commit hash in the directory name. Never put the export
   inside the repository.
4. Create and extract a tar archive of `HEAD` with `git archive`. On Windows,
   use `git -C $repo archive --format=tar --output $archive HEAD`, then
   `tar -xf $archive -C $destination`. On macOS or Linux, use those commands
   with shell-quoted paths. Remove the temporary archive. Do not include a
   `.git` entry. Verify `.codex-plugin/plugin.json` and
   `.agents/plugins/marketplace.json` exist in the export.
5. Compare the export's plugin version with installed version directories under
   `$CODEX_HOME/plugins/cache/review-tools-local/review-tools/`. If the export
   version is not newer, increment its patch number in the exported manifest
   only. Do not edit the repo manifest. Codex 0.174.0 then installs the new
   version and removes the old version's cache directory (seen 2027-01-01).
6. If `review-tools-local` is already registered, remove that marketplace
   registration. Add the export directory with
   `codex plugin marketplace add <export-directory>`.
7. Refresh the installed plugin with
   `codex plugin add review-tools@review-tools-local`. On Windows it can fail
   with "Access is denied" while activating the new cache version; run it
   again (the second try succeeded on 2027-01-01).
8. Read the `Installed plugin root:` line that `codex plugin add` prints and
   confirm that path exists and includes `skills/codex-plugin-refresh/SKILL.md`.
   Report the export path and installed version. Tell the user to start a new Codex session to
   load the refreshed skills.

Keep the current `review-tools` install and marketplace. Remove only temporary
test plugins or exports created by this refresh, and only after confirming their
paths are within the plugin source directory.
