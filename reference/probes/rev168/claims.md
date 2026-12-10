# rev 168: each claim, and the output it stands on

Outputs in this folder:

- `output_source_link_allocations_windows_test_9ba5927769.txt`,
  `output_source_link_errors_windows_test_9ba5927769.txt`,
  `output_source_is_executable_windows_test_9ba5927769.txt`: `git show 9ba5927769:<file>` in the
  vlang worktree of branch `fix-os-to-wide-leaks-2`; 9ba5927769 is the commit adversarial round 1
  reviewed (the branch head is now 728c2e08b8, same subject).
- `output_branch.txt`: the branch name and that 9ba5927769 is a commit there.
- `output_windows_devmode_not_elevated.txt`: `symlink_dev_mode.v` run on the review machine
  (Windows build 26300, Developer Mode on, not elevated, no SeCreateSymbolicLinkPrivilege).

| Claim | Where | Stands on |
| --- | --- | --- |
| The new test called `os.symlink` through a helper with `or { panic(err) }` | SKILL.md, corpus, page | output_source_link_allocations...: `link_fn(origin, ...) or { panic(err) }` in `live_after_links`, called with `os.symlink` |
| Its hard-link half never ran when the symlink failed | SKILL.md, corpus, page | same output: the `os.link` calls come after the `os.symlink` calls in the one test function, and a panic ends it (by reading) |
| Sibling tests skip on 1314 or 87 | SKILL.md, corpus, page | output_source_link_errors...: `if err.code() == 1314 \|\| err.code() == 87 {` then `return`; output_source_is_executable...: `os.symlink(target, link) or {` ... `return` |
| CreateSymbolicLinkW fails with 1314 without Developer Mode or elevation, 87 on older Windows | SKILL.md, corpus, page | By reading only: the comment and codes in output_source_link_errors... ("Older Windows versions or accounts without symlink privileges"), and adversarial round 1 (3 of 3 refuters). Not reproduced here: `symlink_dev_mode.v` meant to show it with flags 0, and on this machine both flags 0 and 2 print ok |
| The review machine could create symbolic links | SKILL.md, corpus, page | output_windows_devmode_not_elevated.txt: both calls print ok |
