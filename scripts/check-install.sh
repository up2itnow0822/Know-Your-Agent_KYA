#!/usr/bin/env bash
# Run the user-facing installation block against the actual verified archive pair.
set -euo pipefail
umask 077
expected=${2:-$(git rev-parse HEAD)}
[[ $expected =~ ^[0-9a-f]{64}$ ]]
kit=${1:-"$PWD/.lake/release/candidates/$expected"}
kit=$(realpath -e "$kit")
version=$(git show "$expected:package.json" | jq -er .version)
work=$(realpath "$(mktemp -d)")
trap 'rm -rf -- "$work"' EXIT
export npm_config_cache=${npm_config_cache:-$(npm config get cache)}
export HOME="$work/home"
mkdir "$HOME"
unset WEBMCP_AGENT_ID

awk '/^## Install both packages and check their versions$/ { section=1; next }
     /^## / { section=0 }
     section && /^```bash$/ { copy=1; next }
     /^```$/ { copy=0 }
     copy { print }' docs/install.md > "$work/install.sh"
test -s "$work/install.sh"
awk '/^## Try an approved reservation$/ { section=1; next }
     /^## / { section=0 }
     section && /^```sh$/ { copy=1; next }
     /^```$/ { copy=0 }
     copy { print }' README.md > "$work/demo.sh"
test -s "$work/demo.sh"
cd "$work"
# A failed first install must leave the official path free for a retry.
export expected kit version
if npm_config_offline=true npm_config_cache="$work/empty-cache" \
    bash ./install.sh >first.log 2>&1; then
  echo 'An offline install unexpectedly succeeded with an empty cache.' >&2
  exit 1
fi
grep -q ENOTCACHED first.log
test ! -e "$HOME/.local/share/kya/$version"
test -z "$(find "$HOME/.local/share/kya" -maxdepth 1 -name '.install.*' -print -quit)"
echo 'PASS interrupted client installation left the destination free for a retry'
source ./install.sh
cmp "$kit/COMMIT" "$install_root/COMMIT"
test -s "$install_root/docs/reconciliation.md"
case "$version" in
  2.1.*|2.2.*) ;;
  *)
    test -s "$install_root/docs/rotation.md"
    test -s "$install_root/scripts/check-rotation.sh"
    ;;
esac
if bash ./install.sh >repeat.log 2>&1; then
  echo 'A repeated install replaced the existing kit.' >&2
  exit 1
fi
grep -q 'Installation already exists' repeat.log
cmp "$kit/COMMIT" "$install_root/COMMIT"
echo 'PASS repeat install preserved the existing kit'
source ./demo.sh
echo 'PASS README commands used the selected installation after moving it into place'
cd "$install_root/client"
npm ci --offline --ignore-scripts --no-audit --no-fund
test "$("$client" --version)" = "$version"
"$client" doctor | jq -e '.status == "ready" and .profile == "webmcp-id/2"' >/dev/null
echo 'PASS installed the matching kit, ran both demos and recovery, and reinstalled the client offline'
