---
name: advreview
description: >
  Shortcut for the adversarial-review skill run as cheaply as it can be, with subagents,
  ending in a token usage report. Usage: /advreview [target] (uncommitted, a PR#, a branch,
  or claims to check); in Claude Code /review-tools:advreview.
---

# Efficient adversarial review

Load the `adversarial-review` skill (in Claude Code: `review-tools:adversarial-review`) with
`$ARGUMENTS`, then follow that skill's instructions exactly, its ask before each round included.
Do not run any other review process in its place.

Run it as efficiently as possible, with subagents:

- Keep the lenses and refuters to the fewest that cover the change, and give each agent only
  the files and diff hunks it needs.
- Run every subagent, the finders and the refuters included, on Sonnet: pass
  `model: 'sonnet'` in the options of each `agent()` call of the Workflow script, and the same
  value on each Agent tool call when the round runs without the Workflow tool. Only an explicit
  `--model <name>` in `$ARGUMENTS` (`--model haiku`) replaces it for that run; remove that flag
  from the arguments before handing them on. A model name elsewhere in the target is part of
  the target.
- When the session has the graphify MCP tools (`get_node`, `get_body`, `get_neighbors`,
  `shortest_path`, `query_graph`), tell every subagent to use them before Grep or reading whole
  files, passing the reviewed tree's full path as `folder` when it is not the session's tree.
  When it does not (graphify is not installed everywhere), fall back to plain Grep and targeted
  file reads, or the V MCP server's AST tools when the session provides one (`v mcp serve`,
  registered as `vlang` in an OpenCode config); never let a missing graphify tool stall the round.
- End the report with a token usage section: tokens per agent (finders and refuters), the
  total, and the main session's share where it is known. Say which numbers are measured and
  which are estimates.
