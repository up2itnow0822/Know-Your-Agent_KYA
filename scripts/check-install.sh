#!/usr/bin/env bash
# Run the user-facing installation block against the actual verified archive pair.
set -euo pipefail
umask 077
expected=${2:-$(git rev-parse HEAD)}
kit=${1:-"$PWD/.lake/release/candidates/$expected"}
kit=$(realpath -e "$kit")
version=$(node -p 'require("./package.json").version')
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
cd "$work"
source ./install.sh
cmp "$kit/COMMIT" "$install_root/COMMIT"
test -s "$install_root/docs/reconciliation.md"
cd "$install_root/client"
npm ci --offline --ignore-scripts --no-audit --no-fund
test "$("$client" --version)" = "$version"
"$client" doctor | jq -e '.status == "ready" and .profile == "webmcp-id/2"' >/dev/null
echo 'PASS installed the matching kit, ran both demos and recovery, and reinstalled the client offline'
