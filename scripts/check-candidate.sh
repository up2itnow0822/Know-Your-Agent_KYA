#!/usr/bin/env bash
# Build exclusively from the standalone snapshot produced by make source-bundle.
set -euo pipefail
umask 077
source "$(dirname -- "${BASH_SOURCE[0]}")/release-scratch.sh"
head=$(git rev-parse HEAD)
source_dir="$PWD/.lake/release/source/$head"
out="$PWD/.lake/release/candidates"
[[ ! -L "$out" ]]
mkdir -p "$out"
if [[ -e "$out/$head" || -L "$out/$head" ]]; then
  echo "Candidate already exists at $out/$head. Use a fresh checkout to rebuild." >&2
  exit 1
fi
work=$(mktemp -d "$out/.build.XXXXXXXX")
scratch=
trap 'rm -rf -- "$work"; [[ -z "$scratch" ]] || rm -rf -- "$scratch"' EXIT
scratch=$(release_scratch "$PWD")
export TMPDIR="$scratch/tmp"
kit="$work/kit"
mkdir "$kit"
cp "$source_dir"/{COMMIT,kya.bundle,SHA256SUMS} "$kit/"
(cd "$kit" && sha256sum -c SHA256SUMS)
printf '%s\n' "$head" | cmp - "$kit/COMMIT"
git -c advice.detachedHead=false clone --quiet "$kit/kya.bundle" "$scratch/restored"
(
  cd "$scratch/restored"
  test "$(git rev-parse HEAD)" = "$head"
  unset WEBMCP_AGENT_ID
  make release
  make exercise
  bash scripts/check-release.sh
  bash scripts/check-maximum-batch.sh
  bash scripts/check-rebuild.sh
  npm ci --no-fund --ignore-scripts --no-audit
  npm run verify
  make interop
  WEBMCP_AGENT_ID="$PWD/.lake/release/agent-id" npm run test:package -- --retain
  changes=$(git status --porcelain --untracked-files=all --ignore-submodules=none)
  test -z "$changes"
  cd .lake/release
  sha256sum -c SHA256SUMS
  cp webmcp-id-linux-x86_64.tar.gz webmcp-id-*.tgz "$kit/"
)
(
  cd "$kit"
  sha256sum COMMIT kya.bundle webmcp-id-linux-x86_64.tar.gz webmcp-id-*.tgz > SHA256SUMS
  sha256sum -c SHA256SUMS
)
(cd "$scratch/restored" && bash scripts/check-install.sh "$kit" "$head")
test "$(git rev-parse HEAD)" = "$head"
mv -T -n "$kit" "$out/$head"
test ! -e "$kit"
echo "PASS verified candidate at $out/$head"
