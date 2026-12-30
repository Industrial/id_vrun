# id_vrun

Run a command and print its output without the noise. The binary is `vrun`.

Build tools print a line for everything that went well. An AI agent pays for each
of those lines again on every later request. `vrun` leaves out progress and passes,
says in one line what it left out, and writes the raw output to a private file:

```text
$ vrun -- cargo test
warning: function `never_called` is never used
 --> src/lib.rs:8:4
...
test tests::online ... ignored, needs network
test tests::case_7_returns_error_code ... FAILED
...
test result: FAILED. 60 passed; 1 failed; 1 ignored; 0 measured; 0 filtered out
error: test failed, to rerun pass `--lib`
[vrun] left out: 1 progress line, 60 passes. Raw output (96 lines): /home/ada/.local/state/vrun/1798309216740-4242.log
```

- **Lossless first.** A line goes only when it has the exact shape a known tool
  prints for progress, a pass or a skip, or when it repeats the line above.
  Errors, warnings, failures, summaries, paths, authors, dates and hosts stay. A
  format it does not know passes through unchanged.
- **Same exit.** The command's exit code, or its death by signal, is vrun's own.
  Signals are passed on. stdout and stderr come out in the order they were written.
- **Streaming.** Lines are printed as they are decided, so a killed command has
  already reported what it did.
- **Nothing else.** No daemon, no network, no allowlist, no telemetry.

## Use

```sh
vrun -- cargo test                          # a program and its arguments
vrun -c 'cd x && cargo test'                # a shell command (bash -c)
set -o pipefail; cargo test 2>&1 | vrun filter cargo    # only the filter
VRUN_DISABLED=1 vrun -- cargo test          # off: exactly as if vrun were not there
```

| Filter | For | Leaves out |
|---|---|---|
| `cargo` | cargo build, check, clippy, test, nextest | `Compiling` and its kind, passed tests |
| `tools` | nix build, eval, flake check, flake show; assay run; prek; moon; git push, fetch, pull | copying, building, evaluating and checking lines, git's object counters, passes, skipped hooks, cache hits, debug log lines, and what `cargo` leaves out, also behind a `drv> ` or `project:task \| ` prefix |
| `status` | git status | the `(use "git add <file>..." ...)` hints |
| `text` | git diff, log, show; any other program under `vrun --` | nothing |
| `watch` | gh run watch, gh pr checks --watch | every refresh but the last, except problem lines the last no longer has |

`vrun -- CMD` picks the filter by program and subcommand, past `with-devenv`,
`devenv shell --`, `nix develop -c`, `nix shell -c`, `direnv exec`, `env`, `timeout`,
`nice`, `nohup`, `stdbuf`, `command`, `X=Y` assignments and `bash -c`.

A small output is never touched: leaving lines out starts once it saves 300 bytes.
Colour codes go too, except under `text`.

### Over the cap

Output that is still over 16 KB is cut: the first 4 KB, then of the middle every
line that looks like an error, a warning, a summary or a file or commit header
(up to 10 KB), then the last 8 KB. The notice counts the rest.

Why 16 KB: in 32,660 Bash results from real Claude Code sessions, 89% of all bytes
were in results under that. Why not more: Claude Code replaces a result over
30,000 characters by a 2 KB preview, so what is printed over the cap stays below it.

### The raw output

`$XDG_STATE_HOME/vrun/*.log`, else `~/.local/state/vrun`: mode 0600 in a 0700
directory. It is kept only if the printed output names it. Each run deletes files
older than 7 days, beyond the newest 200, or beyond 256 MB in all, but none
written in the last hour. One file stops growing at 64 MB, and says so. If the file cannot
be created, nothing is left out.

A command still running after 20 seconds with something left out prints the file's
path then, so that output moved to the background by a timeout names it too.

## Claude Code

```json
{
  "hooks": {
    "PreToolUse": [
      {
        "matcher": "Bash",
        "hooks": [{"type": "command", "command": "vrun hook pre-tool-use", "timeout": 10}]
      }
    ]
  }
}
```

The hook rewrites a Bash call when a filter exists for what it runs:

```text
cd x && bin/with-devenv cargo test
set -o pipefail; cd x && bin/with-devenv cargo test 2>&1 | vrun filter cargo
```

**What it emits.** Only `updatedInput` (the whole input, with `command` changed) and
never a `permissionDecision`, so it approves nothing. The
[hooks reference](https://code.claude.com/docs/en/hooks#pretooluse-decision-control)
says of `updatedInput`: "Claude Code evaluates permission rules against the input
your hook returns."

**Why a pipe.** Rules match one simple command at a time. Behind `vrun -- git push`
a rule `Bash(git push *)` would match nothing, and a deny rule would stop working. In
the pipe the original text is still there, byte for byte. Checked with Claude Code
in default mode: with `Bash` allowed and `Bash(git push *)` denied, a rewritten
`git push` is still denied.

**What it costs in default mode.** Every part needs approval by itself, so a rewritten
command prompts for `set -o pipefail` and `vrun filter ...` too, also where the
original (`git status`, or anything allowed by a rule) would not have. Two allow
rules put that right, and grant nothing: `vrun filter` runs no program.

```json
{"permissions": {"allow": ["Bash(set -o pipefail)", "Bash(vrun filter *)"]}}
```

**What it leaves alone:** pipes, redirects (but a closing `2>&1` is fine),
here-documents, background jobs, `$(...)`, groups, loops, comments, anything after
`set`, `eval` or `exec`, interactive commands, programs without a filter, and any
command that runs cat, head, tail, sed, nl, grep, rg, ls, find or tree. In
sequences (`&&`, `||`, `;`, newlines) each part with a filter gets its own pipe. When
in doubt, or on any error, it prints nothing and the call runs as it was. To see raw
output, add `| cat`.

**One rewriter per call.** Claude Code runs all hooks in parallel on the original
input and, when several return `updatedInput`, "doesn't merge the rewrites or
guarantee which rewrite the tool runs with"
([guide](https://code.claude.com/docs/en/hooks-guide)). Do not combine this hook
with another that rewrites the same commands (`lean-ctx hook rewrite` does).

`VRUN_DISABLED=1` in the session's environment turns the hook and the filter off, for
a sandbox profile that recognises commands by their text.

## MCP server: `vrun mcp`

`vrun mcp` is an MCP server on stdio (JSON-RPC 2.0, one message per line). It is
meant to take over from Claude Code's Bash, Monitor and TaskStop tools:

| Tool | Does |
|---|---|
| `run {command, cwd?, timeout_s?, background?, memory_max?}` | runs `bash -c command`, answers its output through the filter the hook would pick |
| `jobs` | the background jobs: number, state, seconds, command |
| `wait {id, timeout_s?}` | waits for a job, then answers as `run` does |
| `output {id, tail?}` | what a job printed so far (folded, or the last `tail` lines), its report once it ended |
| `kill {id}` | SIGTERM to the job's process group, SIGKILL two seconds later, then its report |

```json
{"mcpServers": {"vrun": {"command": "vrun", "args": ["mcp"]}}}
```

**What it answers.** The output as `vrun --` would print it: noise left out and counted,
the raw file named whenever something was. A command that exits 0 gets nothing else, as
under the Bash tool. Any other gets a first line `exit N` with its duration (`exit 1 3s`),
no longer than the Bash tool's `Exit code N`; a timeout or a kill says so
(`timed out after 120s; killed by signal 15`). `timeout_s` is 120 unless asked, 600 at
most, as for Bash. With nothing left out the raw file is deleted: the answer is all of it.

**Memory.** Every command runs under a memory cap (`memory_max`, default 8G) with no swap,
and an OOM kill takes the whole command, so one command cannot take the host's memory.
`vrun mcp` first starts itself again in a systemd scope of its own,
`systemd-run --user --scope -q --slice=agents.slice -p Delegate=yes`, and gives each
command a cgroup in it (`memory.max`, `memory.swap.max=0`, `memory.oom.group=1`), so no
command waits for systemd to make a scope (17 to 26 ms each). Where that scope cannot be
made (no user systemd, or `VRUN_NO_CAGE=1`), or a command's cgroup cannot, the command runs
as `systemd-run --user --scope -q --slice=agents.slice -p MemoryMax=<memory_max> -p MemorySwapMax=0 -- bash -c …`
instead. Without systemd-run nothing runs.

**Raw files.** Every 200 ms the server looks at the raw file of each running job: one
past 64 MB is stopped (`raw output over 64 MB; killed by signal 15`) and its file cut to
64 MB. Reading a raw file reads at most 64 MB of it. When the server exits, the raw file
of every background job whose output nobody asked for (`wait`, `output`) is deleted.

**Credentials.** Before a command runs, `vctx hook pre-tool-use --rewrite` judges it as if
it were a Bash call (same payload, same policy, same rewrites; `cat a` runs as
`vctx read a`). A denial, an `ask`, a failing or missing vctx, or an answer that is not
JSON refuses the call: it fails closed. A refusal is an error result naming the reason.

**Jobs.** Each tool call is answered by its own fiber, so a long `run` does not hold up
`jobs` or another `run`. A command's output goes straight into its raw file, so a
background job never stalls on a full pipe. When stdin closes, every job still running
gets SIGTERM, and calls still waiting are answered before the server exits.

### Permissions

Claude Code's permission rules match an MCP tool by its name only (`mcp__vrun__run`):
the command is invisible to them. So `run` applies the session's Bash rules itself,
before the credential guard, and once more to the command the guard rewrote:

- **Where from.** `permissions.allow`, `ask` and `deny` entries of the form `Bash`,
  `Bash(…)` from `~/.claude/settings.json` (or `$CLAUDE_CONFIG_DIR`), the project's
  `.claude/settings.json` and `.claude/settings.local.json` (the project is
  `CLAUDE_PROJECT_DIR`, else the server's directory), and
  `/etc/claude-code/managed-settings.json`, read afresh for each command. A settings file
  that cannot be read or is not JSON refuses every command (fail closed). A deny rule
  on the whole tool (`Bash`, `Bash()`, `Bash(*)`) is how the built-in Bash tool is
  switched off when vrun takes it over, so it denies no command here; to deny every
  command, deny `mcp__vrun__run`.
- **The mode.** The mode the session is in for this call, else `VRUN_PERMISSION_MODE`,
  else the `--permission-mode` (or `--dangerously-skip-permissions`) of the Claude Code
  process that started the server, else `defaultMode` from the settings;
  `disableBypassPermissionsMode: "disable"` turns bypass off. Claude Code tells an MCP
  server nothing when the mode changes (shift+tab), but its PreToolUse hook input has
  `permission_mode` and the call's `tool_use_id`, the id the server gets as
  `_meta["claudecode/toolUseId"]` in `tools/call`. So with `vrun hook pre-tool-use` on the
  matcher `mcp__vrun__run`, the hook leaves the mode of each call in
  `$XDG_RUNTIME_DIR/vrun/modes/<tool_use_id>` (0600, in a 0700 directory; files older
  than an hour go) and the server takes it, and removes it, when the call arrives.
  Without the hook, the other sources decide, as before.

  ```json
  {"hooks": {"PreToolUse": [{"matcher": "mcp__vrun__run", "hooks": [{"type": "command", "command": "vrun hook pre-tool-use"}]}]}}
  ```
- **Matching, as Claude Code documents it.** `*` matches any text anywhere; a trailing
  ` *` (or `:*`) also matches the bare command (`Bash(ls *)` matches `ls`, not `lsof`;
  `Bash(ls*)` matches both). The command is split at `&&`, `||`, `;`, `|`, `|&`, `&` and
  newlines, into `$(…)`, backticks and subshells; `timeout`, `time`, `nice`, `nohup`,
  `stdbuf`, `command`, `builtin`, `noglob` and a flagless `xargs` are taken off, and so are
  leading `VAR=value` assignments (for allow only the known-safe ones). Deny beats ask
  beats allow. A deny or ask rule stops a command when any part matches; allow needs
  every part. A command that cannot be split (an open quote, a here-document) is matched
  whole for deny and ask and is never allowed part by part.
- **What happens.** Deny refuses (`refused: denied by Bash(git push *) in …`). Ask
  asks the user through MCP elicitation (`elicitation/create`, form mode: allow or deny,
  and an optional reason the agent is told), once per call, after the credential guard
  (whose refusals are never put to the user). Allow runs it; deny, decline, cancel, an
  error or no answer in 600 s refuses with what the user said (`… Not run: the user
  denied it: use trash.`). A client that does not offer elicitation in `initialize` (or
  in a request's `_meta`) gets the refusal "needs the user's approval" instead, and the
  agent asks the user. `claude -p` offers elicitation but cancels every request at once,
  so there an ask is refused. A command no rule allows runs in bypassPermissions; is
  refused in dontAsk; and in default, acceptEdits, plan and auto is an ask, unless it is
  a read-only command Claude Code runs without asking (`ls`, `cat`, `grep`, `find`
  without `-exec`/`-delete`, `git status`/`log`/`diff`/`show`, …, without a redirection
  or a path outside the directory; acceptEdits adds `mkdir`, `touch`, `mv`, `cp`).

Where it differs from the Bash tool:

1. The prompt is vrun's elicitation form, not Claude Code's permission dialog: it
   allows one call, and has no "don't ask again" that writes an allow rule.
2. Without the hook on `mcp__vrun__run`, a mode changed in the session (shift+tab) is
   not seen unless `VRUN_PERMISSION_MODE` is set.
3. auto mode's classifier is not run: what no rule allows is an ask.
4. The read-only list and the safe environment variables are an approximation of
   Claude Code's (which is not published in full); the paths of redirections are not
   checked, any redirection makes a command not read-only.
5. Deny and ask rules see the command as written and as the guard rewrote it
   (`cat a` → `vctx read a`); allow rules see what runs.
6. A broken settings file refuses everything, where Claude Code reports it and goes on.
7. A deny rule on the whole Bash tool denies nothing here (see "Where from").

## Measured

Characters printed, 2026-12-26, against lean-ctx 3.9.18 (`lean-ctx -c`). *Facts* are the
distinct things an agent would look for in the native output (error and warning
lines, locations, assertion values, summaries, commits, authors, dates, hosts, paths)
and how many of them the filtered output still has.

| Command | native | lean-ctx | vrun | saved | facts kept: lean-ctx | facts kept: vrun |
|---|---:|---:|---:|---:|---:|---:|
| `cargo build` (cold) | 795 | 795 | 418 | 47% | 3/3 | 3/3 |
| `cargo build` (type error) | 646 | 646 | 646 | 0% | 7/7 | 7/7 |
| `cargo test` (63 pass) | 4005 | 706 | 1226 | 69% | 0/1 | 1/1 |
| `cargo test` (1 of 63 fails) | 3849 | 3865 | 1174 | 69% | 8/8 | 8/8 |
| `cargo nextest` (1 of 62 fails) | 5689 | 5710 | 1474 | 74% | 7/7 | 7/7 |
| `cargo clippy` (warnings) | 664 | 415 | 415 | 37% | 4/4 | 4/4 |
| `nix build -L` (30 drvs) | 4483 | 511 | 2563 | 42% | 11/30 | 30/30 |
| `nix build` (fails) | 752 | 752 | 752 | 0% | 3/3 | 3/3 |
| `nix flake check` (fails) | 8904 | 8817 | 568 | 93% | 3/3 | 3/3 |
| `nix flake show` (dotfiles) | 23236 | 1345 | 11394 | 50% | 8/162 | 162/162 |
| `assay run` (27 pass) | 3539 | 977 | 137 | 96% | 1/1 | 1/1 |
| `git status` (dotfiles main) | 5346 | 4389 | 5346 | 0% | 48/48 | 48/48 |
| `git log -20`  | 14916 | 1844 | 14916 | 0% | 40/61 | 61/61 |
| `git show --stat`  | 977 | 115 | 977 | 0% | 1/5 | 5/5 |
| `git show` (large) | 368129 | 363812 | 22171 | 93% | 30/32 | 32/32 |
| `git push`  | 4863 | 333 | 166 | 96% | 1/1 | 1/1 |
| `prek run` (1 of 16 fails) | 1337 | 756 | 255 | 80% | 0/3 (exit 126, not 1) | 3/3 |
| `moon run` (cached) | 815 | 816 | 815 | 0% | 3/3 | 3/3 |

Exit 126 is lean-ctx's allowlist refusing `prek`: the command did not run. What saves
nothing here is content (`git log`, a short error): there is no noise in it to leave out.

How often the hook gets to act is another matter. Of the same 32,660 calls only 248 had a
shape it rewrites: of the 8,219 that name a program with a filter, 95% were piped into
`grep`, `tail` or `head`, or redirected, and those pass through untouched. Agents used to
trimming output themselves have to be told that they no longer need to.

`vrun mcp`'s `run` against the Bash tool, 2026-12-30, 7 runs each, median. Bytes: the
text the agent reads (Bash: the output, plus its `Exit code N` line when the command
failed). ms, server side: Bash = the vctx hook plus `bash -c 'source <shell snapshot>;
eval CMD'`, as the Bash tool runs it; `run` = request written to a warm server to its
answer read (rules, guard, cgroup, command, filter).

| Command | exit | Bash bytes | `run` bytes | Bash ms | `run` ms |
|---|---:|---:|---:|---:|---:|
| `cargo test` (1 of 61 fails) | 101 | 3652 | 1347 | 33 | 54 |
| `git log -20` (dotfiles) | 0 | 17701 | 12814 | 11 | 35 |
| `nix build` (builder fails) | 1 | 507 | 501 | 107 | 123 |
| `ls -la` (16.7 KB) | 0 | 16706 | 12087 | 13 | 33 |
| `cargo test` (60 pass) | 0 | 2145 | 460 | 30 | 53 |
| `git status` | 0 | 577 | 576 | 42 | 60 |
| `echo hello` | 0 | 6 | 5 | 8 | 21 |
| `git show --stat HEAD` | 0 | 1087 | 1086 | 13 | 32 |
| `cargo build` (fresh) | 0 | 72 | 71 | 23 | 53 |
| `git diff --stat HEAD~5` | 0 | 970 | 969 | 23 | 41 |

`run` never prints more. On the server side it costs 13 to 30 ms more per call: the rules
(about 3 ms), the bash it runs the command in, and polling. Claude Code's own cost per
call is larger and goes the other way: in this machine's session transcripts the fastest
tenth of Bash calls took 106 ms from call to result (`echo`: 82 ms), of MCP calls 27 ms
(`mcp__vctx__read`), about 70 ms against 25 ms on top of the command. A `run` call is so
about 15 to 30 ms faster end to end than the same Bash call. Before the per-job cgroups,
the scope systemd made for each command added another 17 to 26 ms.

## Development

[devenv](https://devenv.sh): `devenv shell`, then `check` (fmt, clippy, tests, packaging)
and `check-nix` (the flake's checks). `devenv test` runs both, as CI does. See
[AGENTS.md](AGENTS.md).

Written in [Voltaic](https://github.com/Industrial/voltaic) on
[id_effect](https://github.com/Industrial/id_effect).

```nix
inputs.id_vrun = {
  url = "github:Industrial/id_vrun/v0.1.0";
  inputs.nixpkgs.follows = "nixpkgs";
};
# environment.systemPackages = [inputs.id_vrun.packages.${system}.default];
```

## License

MIT
