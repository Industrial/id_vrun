//! id_vrun (binary `vrun`): run a command and print its output without the noise.
//!
//! The source is Voltaic on id_effect:
//! - `src/noise.vlt`: which line is noise, which must survive (pure).
//! - `src/engine.vlt`: the streaming filter, the cap and the notice (pure).
//! - `src/command.vlt`: reading a shell command: what runs, which filter (pure).
//! - `src/hook.vlt`: Claude Code's PreToolUse hook (pure).
//! - `src/perms.vlt`: Claude Code's Bash permission rules, for `vrun mcp` (pure).
//! - `src/spill.vlt`: the raw output's private file and its retention.
//! - `src/live.vlt`: pipes, signals, the child, and the event loop.
//! - `src/ports.vlt`, `src/jobs.vlt`, `src/serve.vlt`, `src/host.vlt`: `vrun mcp`: its capabilities,
//!   its decisions (pure), its tools over the capabilities, and the live capabilities.
//! - `src/app.vlt`: the command line.
//!
//! `build.rs` compiles them into `OUT_DIR`, and these `include!`s are the only Rust in the library.

// Lints on the shape of Voltaic's emitted Rust, not on decisions in the source.
#![allow(
    clippy::collapsible_if,
    clippy::collapsible_else_if,
    clippy::manual_flatten,
    clippy::needless_borrow,
    clippy::needless_borrows_for_generic_args,
    clippy::no_effect,
    clippy::question_mark,
    clippy::redundant_closure,
    clippy::redundant_pattern_matching,
    clippy::unused_unit,
    clippy::while_let_on_iterator,
    clippy::explicit_counter_loop
)]

macro_rules! voltaic {
    ($($name:ident),*) => {$(
        pub mod $name {
            include!(concat!(env!("OUT_DIR"), "/", stringify!($name), ".rs"));
        }
    )*};
}

voltaic!(
    noise, engine, command, hook, perms, spill, live, ports, jobs, serve, host, app
);
