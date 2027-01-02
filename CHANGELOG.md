# Changelog

## Unreleased

- `vrun mcp` asks the user through MCP elicitation for a command an ask rule (or the mode)
  would prompt for, when the client offers elicitation: allow runs it, anything else
  refuses with the user's answer. Without elicitation it refuses as before (#10).
- `vrun mcp` sees the permission mode the session is in for each call: `vrun hook
  pre-tool-use` on `mcp__vrun__run` leaves it under `$XDG_RUNTIME_DIR/vrun/modes`, named
  by the call's tool-use id, which the server gets in `_meta` (#9).
- `vrun mcp` reads a deny rule on the whole Bash tool (`Bash`, `Bash()`, `Bash(*)`) as the
  switch that hands the shell to vrun, not as denying every command (#13).

- `vrun mcp`: an MCP server on stdio with the tools `run`, `jobs`, `wait`, `output` and
  `kill`. Each command is judged by `vctx hook pre-tool-use` first (fail closed), runs in
  a `systemd-run --user --scope` in agents.slice under MemoryMax (default 8G) with no
  swap, and is answered through the filter the hook would pick.
- `vrun mcp` applies the session's Claude Code Bash permission rules (allow, ask, deny from
  every settings layer, and the permission mode) to each `run`: deny and ask refuse, see
  the README for where it differs from the Bash tool (#5).
- `vrun mcp` stops a job whose raw output passes 64 MB and cuts the file, reads at most
  64 MB of one, and deletes the raw files of background jobs nobody read at exit (#6).
- `vrun mcp` runs in a delegated systemd scope of its own and gives each command a cgroup
  with its memory cap there, instead of a scope per command; first polls are 1 ms apart.

## 0.4.6

### Fixes and other changes

- chore(deps): bump 3 dependencies to their latest releases (#30) (e21fb42)

## 0.4.5

### Fixes and other changes

- chore(deps): bump 2 dependencies to their latest releases (#27) (a374a19)

## 0.4.4

### Fixes and other changes

- chore(deps): bump id_vcov to v0.2.1 (#24) (85d9796)

## 0.4.3

### Fixes and other changes

- fix(deps): back to id_effect 0.13.0 (#21) (3bfa568)

## 0.4.2

### Fixes and other changes

- chore(deps): bump id_vcov to v0.2.0 (#19) (5765045)

## 0.4.1

### Fixes and other changes

- chore(deps): bump 2 dependencies to their latest releases (#16) (d832988)

## 0.4.0

### Features

- feat(mcp): ask through MCP elicitation, and see the live permission mode (#9, #10) (#13) (61b8429)

## 0.3.0

### Features

- feat(mcp): permission rules, raw-file cap, per-job cgroups (#5, #6) (#8) (7a0819c)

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
