# Changelog

## Unreleased

- `vrun mcp`: an MCP server on stdio with the tools `run`, `jobs`, `wait`, `output` and
  `kill`. Each command is judged by `vctx hook pre-tool-use` first (fail closed), runs in
  a `systemd-run --user --scope` in agents.slice under MemoryMax (default 8G) with no
  swap, and is answered through the filter the hook would pick.

## 0.1.0

First release.

- `vrun -- CMD`, `vrun -c 'SHELL COMMAND'` and `vrun filter KIND`: a command's output
  without progress and passes, its exit status and signals preserved, the raw output in a
  private file.
- Filters for cargo, nix, assay, git, prek, moon and gh's watch commands; a 16 KB cap that
  keeps the error lines.
- `vrun hook pre-tool-use`: Claude Code's PreToolUse hook for Bash.
- `VRUN_DISABLED=1` turns all of it off.
