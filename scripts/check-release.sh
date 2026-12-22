#!/usr/bin/env bash
# Exercise the packaged binary and both published native walkthroughs.
set -euo pipefail
umask 077
root=$(mktemp -d)
trap 'rm -rf -- "$root"' EXIT
cd .lake/release
sha256sum -c SHA256SUMS
tar -xzf webmcp-id-linux-x86_64.tar.gz -C "$root"
instructions=$(find "$root" -name AGENTS.md -print -quit)
test -z "$instructions"
cmp ../../LICENSE "$root/LICENSE"
cmp ../../LICENSE-MIT "$root/LICENSE-MIT"
for script in setup-lean.sh check-release.sh check-reconciliation.sh check-rotation.sh exercise.sh; do
  cmp "../../scripts/$script" "$root/scripts/$script"
done
cd "$root"
export PATH=/usr/bin:/bin
export TMPDIR="$root/fixtures"
mkdir "$TMPDIR"
export bin="$root/agent-id"
./agent-id demo
awk '/^```bash$/ {copy=1; next} /^```$/ {copy=0} copy' docs/native.md > first.sh
awk '/^```sh$/ {copy=1; next} /^```$/ {copy=0} copy' docs/native.md > second.sh
test -s first.sh
test -s second.sh
bash first.sh | sed '/^Private exercise directory/d'
(
  cd "$TMPDIR"/tmp.*
  bash "$root/second.sh"
  jq -e '.count == 10' current-head.json
)
echo 'PASS packaged CLI, four-role reservation, historical checkpoint and two ordered denials'
bash scripts/exercise.sh "$bin"
bash scripts/check-reconciliation.sh "$bin"
bash scripts/check-rotation.sh "$bin"
