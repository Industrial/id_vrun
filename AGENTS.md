# Agent instructions

id_vrun is one small tool in its own repository: a crate (`id_vrun`, binary
`vrun`) and a flake (package, overlay, checks). It is part of a set of `id_v*`
tools kept on each other's latest releases by
[equilibrium](https://github.com/Industrial/equilibrium).

## Layout

| Path | What |
|------|------|
| `src/noise.vlt` | Pure: which line is noise, which must survive. Every pattern lives here |
| `src/engine.vlt` | Pure: the streaming filter, the cap, the closing notice |
| `src/command.vlt` | Pure: reading a shell command; which filter a program gets |
| `src/hook.vlt` | Pure: Claude Code's PreToolUse hook |
| `src/spill.vlt` | The raw output's private file and its retention |
| `src/live.vlt` | Pipes, signals, the child process, the event loop; the only file that touches them |
| `src/ports.vlt` | `vrun mcp`'s capabilities: Guard, Procs, Clock |
| `src/jobs.vlt` | Pure: `vrun mcp`'s decisions: arguments, the scope, the filter, the guard's answer, reports |
| `src/serve.vlt` | `vrun mcp`'s tools and wire over the capabilities; tested on in-memory ones |
| `src/host.vlt` | The live capabilities (vctx, processes, clock) and the stdio loop |
| `src/app.vlt` | The command line and the off switch |
| `src/lib.rs`, `src/main.rs`, `tests/suite.rs` | `include!`s of the generated Rust, and the entry point |
| `tests/fixtures`, `tests/golden` | Real tool outputs, and what the filter makes of them |
| `tests/vlt` | Golden, property and command-line tests |
| `coverage.toml` | `min = N`, the coverage gate's minimum; nothing else is allowed in it |
| `nix/package.nix` | The package, from `Cargo.lock` alone (no generated Cargo.nix) |
| `devenv.nix` | The development environment; `flake.nix` never imports it |

## Commands

Run everything through devenv; nothing else is assumed on PATH.

```sh
devenv shell -- check                      # fmt, clippy -D warnings, tests, cargo package
devenv shell -- check-nix                  # alejandra, nix flake check
devenv shell -- coverage                   # cargo llvm-cov, then id_vcov check against coverage.toml
devenv test                                # both: the CI gate
VRUN_BLESS=1 devenv shell -- cargo test    # rewrite tests/golden; read the diff before committing
```

## Coverage

Line coverage of the `.vlt` source is gated in CI (the `coverage` job, run by
[id_vcov](https://github.com/Industrial/id_vcov) at the pin of flake.nix's
`id_vcov` input) at the ratchet value in `coverage.toml` (`min = N`, nothing else).
There are no exclusions and none may be added: no ignore comments, no exclude list,
no path filter. A path without a test seam gets a capability with a live and an
in-memory implementation, not an exception. The value may only rise.

## Rules

- Lossless first. Never add a pattern that could match an error, a warning, a
  failure, a summary, or a path, author, date or host someone may need. A
  pattern is anchored at both ends, and matches the exact shape one tool prints.
- A new pattern or filter needs a fixture from the real tool. Make it in a demo
  project: no private paths, names or transcripts in this repository.
- The hook decides nothing (no `permissionDecision`), keeps the command's text
  byte for byte, and prints nothing whenever it is unsure.
- The hook never touches a command that runs cat, head, tail, sed, nl, grep, rg,
  ls, find or tree: vctx's hook rewrites those, and Claude Code picks only one
  rewrite of a call.
- Source is Voltaic (`.vlt`) on id_effect. Hand-written Rust only in `rust` blocks
  where a system call or an async read needs it. No hand-rolled loops, timers or
  retries around effects: `Stream`, `Queue` and `Schedule` have them.
- In Voltaic, `|` rows on adjacent lines are one if/else chain. Two separate
  conditions need a blank line between them.
- Voltaic and id_effect are pinned exactly (`=x.y.z`).
- `Cargo.lock` is committed and is what Nix builds from. Never hand-edit it.
- Commits are conventional (`feat:`, `fix:`, `chore:` …): equilibrium picks the
  next release version from them.

## Releases

A tag `vX.Y.Z` is a release. `publish.yml` checks the tag against Cargo.toml's
version, creates the GitHub Release, attaches the binary, .crate, SBOM and build
provenance, and publishes to crates.io once Trusted Publishing is configured for
the crate (the owner does the first publish). Tags are not signed. Flake consumers
pin the tag (`github:Industrial/id_vrun/vX.Y.Z`), and equilibrium moves that pin.
