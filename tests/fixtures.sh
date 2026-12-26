#!/usr/bin/env bash
# Makes tests/fixtures: real outputs from a neutral demo project under /tmp/vrun-demo.
# Needs cargo, cargo-nextest, git, nix, prek and moon. Afterwards: VRUN_BLESS=1 cargo test.
# assay_*.txt and gh_*.txt were captured by hand (an assay suite, this repository's CI).
set -u; unset RUST_LOG RUST_BACKTRACE
OUT=$(cd "$(dirname "$0")" && pwd)/fixtures
D=/tmp/vrun-demo; rm -rf $D; mkdir -p $D; cd $D
export CARGO_TARGET_DIR=$D/app/target RUSTC_WRAPPER= GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null CARGO_TERM_COLOR=auto
export GIT_AUTHOR_NAME="Ada Example" GIT_AUTHOR_EMAIL=ada@example.org GIT_COMMITTER_NAME="Ada Example" GIT_COMMITTER_EMAIL=ada@example.org
cap() { local n=$1; shift; "$@" >"$OUT/$n.txt" 2>&1; echo "$n rc=$? $(wc -c <"$OUT/$n.txt")"; }

mkdir -p app/src app/tests && cd app
cat >Cargo.toml <<'E'
[package]
name = "demo"
version = "0.1.0"
edition = "2021"
[dependencies]
thiserror = "2"
regex = "1"
serde = { version = "1", features = ["derive"] }
E
{
    cat <<'E'
//! Demo.
/// Adds.
///
/// ```
/// assert_eq!(demo::add(1, 2), 3);
/// ```
pub fn add(a: i32, b: i32) -> i32 { a + b }
#[derive(Debug, thiserror::Error)]
#[error("parse error")]
pub struct ParseError;
#[cfg(test)]
mod tests {
    use super::*;
E
    for i in $(seq 1 60); do echo "    #[test] fn case_${i}_returns_error_code() { assert_eq!(add($i, 1), $((i+1))); }"; done
    echo '    #[test] #[ignore = "needs network"] fn online() {}'
    echo '    #[test] #[should_panic(expected = "boom")] fn panics() { panic!("boom") }'
    echo "}"
} >src/lib.rs
cat >src/main.rs <<'E'
fn main() { println!("{}", demo::add(1, 2)); }
E
cat >tests/api.rs <<'E'
#[test] fn adds() { assert_eq!(demo::add(2, 2), 4); }
E
git init -q -b main . && printf 'target/\n' >.gitignore && git add -A
cap cargo_build cargo build
cap cargo_build_fresh cargo build -v
cap cargo_test_pass cargo test
cap cargo_nextest_pass cargo nextest run
cap cargo_clippy_pass cargo clippy --all-targets
git add -A; git commit -qm "feat: demo crate"
# failures
sed -i 's/case_7_returns_error_code() { assert_eq!(add(7, 1), 8)/case_7_returns_error_code() { println!("captured line"); assert_eq!(add(7, 1), 9, "seven is wrong")/' src/lib.rs
sed -i 's/^pub fn add/#[allow(dead_code)] fn unused_ok() {}\nfn never_called() {}\npub fn add/' src/lib.rs
cap cargo_test_fail cargo test
cap cargo_nextest_fail cargo nextest run
cap cargo_clippy_warn cargo clippy --all-targets
cap cargo_clippy_deny cargo clippy --all-targets -- -D warnings
cp src/main.rs m; printf 'fn main() { let x: i32 = "no"; println!("{}", demo::add(1, 2)) }\n' >src/main.rs
cap cargo_build_error cargo build
cp m src/main.rs; rm m
cap git_status git status
cap git_diff git diff
git add -A; git commit -qm "fix: seven, really" -m "A body line that explains why."
for i in $(seq 1 12); do echo "$i" >>notes.txt; git add -A; git commit -qm "chore: note $i"; done
cap git_log git log
cap git_show_stat git show --stat HEAD~12
cap git_show git show HEAD~12
git init -q -b main --bare $D/remote.git; git remote add origin $D/remote.git
cap git_push git push --progress -u origin main
git clone -q $D/remote.git $D/other
echo more >>notes.txt; git add -A; git commit -qm "chore: more"; git push -q
cd $D/other; cap git_fetch git fetch --progress; cap git_pull git pull --progress
git commit -q --allow-empty -m diverge; git -C $D/app commit -q --allow-empty -m d2; git -C $D/app push -q
cap git_push_rejected git push --progress
cd $D/app
# prek
cat >.pre-commit-config.yaml <<'E'
repos:
  - repo: local
    hooks:
E
for i in $(seq 1 14); do printf '      - {id: h%s, name: check number %s, language: system, entry: "true", files: "\\\\.rs$"}\n' $i $i; done >>.pre-commit-config.yaml
printf '      - {id: py, name: python only, language: system, entry: "true", files: "\\\\.py$"}\n' >>.pre-commit-config.yaml
RUST_LOG=debug cap prek_debug prek run --all-files
cap prek_pass prek run --all-files
printf '      - {id: bad, name: strict check, language: system, entry: "sh -c '"'echo src/lib.rs:3: bad thing; exit 1'"'", pass_filenames: false}\n' >>.pre-commit-config.yaml
cap prek_fail prek run --all-files
# moon
mkdir -p .moon
printf 'projects:\n  - "."\nvcs:\n  client: "git"\n' >.moon/workspace.yml
cat >moon.yml <<'E'
language: 'rust'
tasks:
  test: {command: 'cargo test --test api', inputs: ['src/**/*', 'tests/**/*']}
  bad: {script: "echo src/x.rs:1: broken; exit 3", inputs: ["src/**/*"]}
E
cap moon_run moon run demo:test
[ -s "$OUT/moon_run.txt" ] && cap moon_ids moon query projects
P=$(basename $PWD)
cap moon_first moon run $P:test
cap moon_cached moon run $P:test
cap moon_fail moon run $P:bad
# nix
mkdir -p $D/fl && cd $D/fl && git init -q -b main .
cat >flake.nix <<'E'
{
  description = "demo";
  outputs = { self }: let
    mk = name: script: derivation { inherit name; system = "x86_64-linux"; builder = "/bin/sh"; args = ["-c" script]; salt = "@SALT@"; };
  in {
    packages.x86_64-linux = {
      default = mk "good" "echo building good; echo ok > $out";
      bad = mk "bad" "echo compiling; echo 'src/x.c:3: error: expected ;' >&2; exit 2";
    } // builtins.listToAttrs (map (i: { name = "pkg${toString i}"; value = mk "pkg${toString i}" "echo warning: step ${toString i}; echo x > $out"; }) (builtins.genList (x: x) 30));
    checks.x86_64-linux = self.packages.x86_64-linux // { bad = mk "bad-check" "echo FAILED one; exit 1"; };
    nixosConfigurations = { };
  };
}
E
sed -i "s/@SALT@/$(date +%s)/" flake.nix; git add -A
ALL=$(for i in $(seq 0 29); do printf '.#pkg%s ' $i; done)
cap nix_build_L nix build -L --no-link $ALL
cap nix_build_fail nix build -L --no-link .#bad .#default
cap nix_flake_check nix flake check -L
cap nix_flake_show nix flake show
cap nix_eval nix eval .#default.drvPath
cap nix_eval_fail nix eval .#nope
