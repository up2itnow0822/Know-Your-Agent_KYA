#!/usr/bin/env bash
# Retain only the full history of the release commit, even on detached CI checkouts.
set -euo pipefail
umask 077
source "$(dirname -- "${BASH_SOURCE[0]}")/release-scratch.sh"
export GIT_NO_REPLACE_OBJECTS=1 GIT_NO_LAZY_FETCH=1

fail() { printf 'source-bundle: %s\n' "$*" >&2; exit 1; }
require_clean() {
  local changes
  changes=$(git status --porcelain --untracked-files=all --ignore-submodules=none)
  [[ -z "$changes" ]] || fail "Commit or put aside all changes and untracked files first."
}

[[ $(git rev-parse --show-toplevel) == "$(pwd -P)" ]] || fail "Run at the Git checkout root."
[[ $(git rev-parse --show-object-format) == sha256 ]] || fail "KYA requires SHA-256 Git objects."
[[ $(git rev-parse --is-shallow-repository) == false ]] || fail "Fetch the complete history first."
head=$(git rev-parse --verify 'HEAD^{commit}')
require_clean
# A file removed from the current tree still travels in a full-history bundle.
state=$(git log -1 --full-history --format=%H "$head" -- \
  ':(icase)*.key' ':(icase)*.seed' ':(icase)*.sqlite' ':(icase)*.sqlite-*' \
  ':(icase)*.sqlite3' ':(icase)*.sqlite3-*' ':(icase)*.db' ':(icase)*.db-*')
[[ -z "$state" ]] || fail "Key or database paths in history at $state. No bundle created."

out=.lake/release/source
for path in .lake .lake/release "$out"; do
  [[ ! -L "$path" ]] || fail "Refusing symlink at $path."
  mkdir -p "$path"
done
work=$(mktemp -d "$out/.build.XXXXXXXX")
scratch=
trap 'rm -rf -- "$work"; [[ -z "$scratch" ]] || rm -rf -- "$scratch"' EXIT
scratch=$(release_scratch "$PWD")
export TMPDIR="$scratch/tmp"
target="$out/$head"
payload="$work/$head"
if [[ -e "$target" || -L "$target" ]]; then
  # A second run verifies the existing snapshot without replacing any files.
  [[ -d "$target" && ! -L "$target" ]] || fail "Unexpected output at $target."
  payload=$target
  for name in COMMIT kya.bundle SHA256SUMS; do
    [[ -f "$payload/$name" && ! -L "$payload/$name" ]] || fail "Invalid $target/$name."
  done
else
  mkdir "$payload"
  printf '%s\n' "$head" > "$payload/COMMIT"
  git bundle create --version=3 "$payload/kya.bundle" HEAD
  (cd "$payload" && sha256sum COMMIT kya.bundle > SHA256SUMS)
fi

printf '%s\n' "$head" | cmp - "$payload/COMMIT"
(cd "$payload" && sha256sum COMMIT kya.bundle | cmp - SHA256SUMS)
bundle="$payload/kya.bundle"
git bundle verify "$bundle"
[[ $(git bundle list-heads "$bundle") == "$head HEAD" ]] || fail "Unexpected bundle refs."
git -c advice.detachedHead=false clone --quiet "$bundle" "$scratch/restored"
(
  cd "$scratch/restored"
  [[ $(git rev-parse HEAD) == "$head" ]] || fail "Restored the wrong commit."
  [[ $(git rev-parse --is-shallow-repository) == false ]] || fail "Incomplete history."
  git fsck --full
  require_clean
)
[[ $(git rev-parse HEAD) == "$head" ]] || fail "HEAD changed during verification."
require_clean
if [[ "$payload" != "$target" ]]; then
  mv -n "$payload" "$out/"
  [[ ! -e "$payload" ]] || fail "Output appeared during verification at $target."
fi
printf 'PASS restored clean SHA-256 source from %s/kya.bundle\n' "$target"
