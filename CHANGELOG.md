# Changelog

## Unreleased

- `vrun mcp`: an MCP server on stdio with the tools `run`, `jobs`, `wait`, `output` and
  `kill`. Each command is judged by `vctx hook pre-tool-use` first (fail closed), runs in
  a `systemd-run --user --scope` in agents.slice under MemoryMax (default 8G) with no
  swap, and is answered through the filter the hook would pick.

## 0.2.0

### Features

- feat: vrun mcp, an MCP server with run, jobs, wait, output and kill (#4) (224b149)

### Fixes and other changes

- test: gate .vlt line coverage with id_vcov at 97% (97.7% measured) (#3) (ada611c)

## 0.1.0

First release.

- `vrun -- CMD`, `vrun -c 'SHELL COMMAND'` and `vrun filter KIND`: a command's output
  without progress and passes, its exit status and signals preserved, the raw output in a
  private file.
- Filters for cargo, nix, assay, git, prek, moon and gh's watch commands; a 16 KB cap that
  keeps the error lines.
- `vrun hook pre-tool-use`: Claude Code's PreToolUse hook for Bash.
- `VRUN_DISABLED=1` turns all of it off.
