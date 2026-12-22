# Install a matching local evaluation kit

Install the native `agent-id` and Node.js `webmcp-id` packages from the **same kit** on Linux x86-64. This guide covers 2.1.0 and subsequent compatible 2.x builds. Independent assessment and production approval remain open. No money moves in either demo.

Use Node.js 24, Bash, Git with SHA-256 object support, an authenticated [GitHub CLI](https://cli.github.com/), jq, GNU coreutils, tar, gzip and unzip. Native runtime dependencies are compatible glibc, libgcc, `libsodium.so.23` and `libsqlite3.so.0` (SQLite 3.37+). On Ubuntu 24.04 these libraries are provided by `libc6 libgcc-s1 libsodium23 libsqlite3-0`.

Choose one starting point in a fresh Bash shell. Download a verified main build, use an existing [local candidate](#use-a-local-candidate), or [build from source](#build-the-same-kit-from-trusted-source). Then install in that shell. The temporary download directory remains available for inspection.

The GitHub paths install the current `main` revision by default. To reproduce a specific build, first set `KYA_COMMIT` to its full 64-character main commit from a trusted build record. Each path reads the version from the selected source revision. Save that commit alongside the kit so a future change to `main` cannot change your selection.

## Verify a successful main build before extracting

These commands select a successful `main` push run of `build.yml` for the chosen commit and compare the ZIP with the artifact digest reported by GitHub. This path depends on trust in the repository, workflow and authenticated GitHub API.

```bash
set -euo pipefail
umask 077
test "$(uname -sm)" = 'Linux x86_64'
test "$(node -p 'process.versions.node.split(".")[0]')" = 24
repo=up2itnow0822/Know-Your-Agent_KYA
work=$(mktemp -d)
expected=${KYA_COMMIT-$(gh api "repos/$repo/git/ref/heads/main" --jq '.object.sha')}
[[ $expected =~ ^[0-9a-f]{64}$ ]]
version=$(gh api -H 'Accept: application/vnd.github.raw+json' \
  "repos/$repo/contents/package.json?ref=$expected" | jq -er .version)
[[ $version =~ ^2\.[1-9][0-9]*\.[0-9]+$ ]] || { echo 'Use the guide for this revision.' >&2; exit 1; }
printf 'Selected KYA %s at %s\n' "$version" "$expected"
run=$(gh run list --repo "$repo" --workflow build.yml --branch main \
  --event push --status success --commit "$expected" --limit 1 \
  --json databaseId --jq '.[0].databaseId // empty')
test -n "$run" || { echo 'No successful main build for this commit.' >&2; exit 1; }
gh run view "$run" --repo "$repo" --json url,headSha,event,conclusion
gh api "repos/$repo/actions/runs/$run/artifacts?per_page=100" > "$work/artifacts.json"
artifact=$(jq -er --arg name "kya-linux-x86_64-$expected" '
  [.artifacts[] | select(.name == $name and .expired == false)] |
  if length == 1 then .[0] else error("Matching kit unavailable or expired") end
' "$work/artifacts.json")
artifact_id=$(jq -er '.id' <<< "$artifact")
digest=$(jq -er '.digest' <<< "$artifact")
[[ $digest =~ ^sha256:[0-9a-f]{64}$ ]]
gh api "repos/$repo/actions/artifacts/$artifact_id/zip" > "$work/kit.zip"
printf '%s  %s\n' "${digest#sha256:}" "$work/kit.zip" | sha256sum -c -
# Only extract after the GitHub artifact digest matches.
mkdir "$work/kit"
unzip -q "$work/kit.zip" -d "$work/kit"
kit="$work/kit"
```

Actions retains kits for 14 days. If the run is pending, wait for its successful completion. If its kit has expired, use the source build below. Continue at [installation](#install-both-packages-and-check-their-versions).

## Use a local candidate

In a trusted checkout where `make candidate` has completed, select its current commit and matching output directory. This path works on a development branch before merging and requires no GitHub CLI.

```bash
set -euo pipefail
umask 077
expected=$(git rev-parse 'HEAD^{commit}')
version=$(git show "$expected:package.json" | jq -er .version)
kit="$PWD/.lake/release/candidates/$expected"
```

## Install both packages and check their versions

Continue in the same shell. The fixed filenames and checksums verify consistency within the kit. A checksum file shipped alongside a package cannot establish its origin. The commands test a temporary installation before moving it into place. If a download or a check fails, correct the problem and repeat from your selected starting point. An existing installation is left untouched.

```bash
set -euo pipefail
umask 077
[[ $expected =~ ^[0-9a-f]{64}$ ]]
[[ $version =~ ^2\.[1-9][0-9]*\.[0-9]+$ ]] || { echo 'Use the guide for this revision.' >&2; exit 1; }
printf '%s\n' "$expected" | cmp - "$kit/COMMIT"
(
  cd "$kit"
  sha256sum COMMIT kya.bundle webmcp-id-linux-x86_64.tar.gz \
    "webmcp-id-$version.tgz" | cmp - SHA256SUMS
)
install_base="$HOME/.local/share/kya"
install_root="$install_base/$version"
mkdir -p "$install_base"
if [[ -e "$install_root" || -L "$install_root" ]]; then
  printf 'Installation already exists at %s\n' "$install_root" >&2
  exit 1
fi
(
  stage=$(mktemp -d "$install_base/.install.XXXXXXXX")
  trap 'rm -rf -- "$stage"' EXIT
  tar -xzf "$kit/webmcp-id-linux-x86_64.tar.gz" -C "$stage" \
    agent-id LICENSE LICENSE-MIT LEAN-LICENSE LEAN-LICENSES \
    README.md SECURITY.md CHANGELOG.md docs scripts/check-reconciliation.sh
  cp "$kit/COMMIT" "$kit/webmcp-id-$version.tgz" "$stage/"
  case "$version" in
    2.1.*|2.2.*) ;;
    *) tar -xzf "$kit/webmcp-id-linux-x86_64.tar.gz" -C "$stage" scripts/check-rotation.sh ;;
  esac
  mkdir "$stage/client"
  (
    cd "$stage/client"
    npm init --yes >/dev/null
    npm install --ignore-scripts --no-audit --no-fund "../webmcp-id-$version.tgz"
  )
  export WEBMCP_AGENT_ID="$stage/agent-id"
  client="$stage/client/node_modules/.bin/webmcp-id"
  test "$("$WEBMCP_AGENT_ID" --version)" = "$version"
  test "$("$client" --version)" = "$version"
  "$WEBMCP_AGENT_ID" doctor
  "$WEBMCP_AGENT_ID" demo
  "$client" doctor
  "$client" demo
  bash "$stage/scripts/check-reconciliation.sh" "$WEBMCP_AGENT_ID"
  if [[ -f "$stage/scripts/check-rotation.sh" ]]; then
    bash "$stage/scripts/check-rotation.sh" "$WEBMCP_AGENT_ID"
  fi
  mv -T -n -- "$stage" "$install_root"
  test ! -e "$stage"
  trap - EXIT
)
export WEBMCP_AGENT_ID="$install_root/agent-id"
client="$install_root/client/node_modules/.bin/webmcp-id"
test "$("$WEBMCP_AGENT_ID" --version)" = "$version"
test "$("$client" --version)" = "$version"
"$WEBMCP_AGENT_ID" --version
"$client" --version
# Both print the selected version.
```

The native demo uses temporary keys and a private ledger. The Node demo adds a local HTTP listener. The installed npm tarball remains beside the client so its lockfile's local package path survives removal of the downloaded kit. Continue with [native operations](native.md) and the [Node client](node.md).

In a new shell, set `version` to the installed version printed above. Use `export WEBMCP_AGENT_ID="$HOME/.local/share/kya/$version/agent-id"` and `client="$HOME/.local/share/kya/$version/client/node_modules/.bin/webmcp-id"`. The file beside `agent-id` named `COMMIT` contains the matching revision. Starting with 2.3.0, the installer also rehearses [worker rotation](rotation.md) with temporary identities.

## Build the same kit from trusted source

For a source build, also install `build-essential binutils ca-certificates curl zstd diffutils findutils gawk sed` on Ubuntu 24.04. `scripts/setup-lean.sh` installs Lean 4.37.0 after checking its pinned download hash. `make candidate` requires full history and Node.js 24, verifies both packages from a restored source bundle and retains the tested archives together.

Use a fresh Bash shell with the prerequisites above. Obtain the expected SHA-256 commit from the trusted ref before fetching source.

```bash
set -euo pipefail
umask 077
repo=up2itnow0822/Know-Your-Agent_KYA
expected=${KYA_COMMIT-$(gh api "repos/$repo/git/ref/heads/main" --jq '.object.sha')}
[[ $expected =~ ^[0-9a-f]{64}$ ]]
source_root=$(mktemp -d)
git init --object-format=sha256 "$source_root"
git -C "$source_root" remote add origin "https://github.com/$repo.git"
git -C "$source_root" fetch origin main
git -C "$source_root" merge-base --is-ancestor "$expected" FETCH_HEAD
git -C "$source_root" checkout --detach "$expected"
test "$(git -C "$source_root" rev-parse HEAD)" = "$expected"
test "$(git -C "$source_root" rev-parse --show-object-format)" = sha256
version=$(git -C "$source_root" show "$expected:package.json" | jq -er .version)
[[ $version =~ ^2\.[1-9][0-9]*\.[0-9]+$ ]] || { echo 'Use the guide for this revision.' >&2; exit 1; }
printf 'Selected KYA %s at %s\n' "$version" "$expected"
(
  cd "$source_root"
  sh scripts/setup-lean.sh
  make candidate
)
kit="$source_root/.lake/release/candidates/$expected"
```

Then run the [installation block](#install-both-packages-and-check-their-versions) in that shell. Retain the kit and expected commit in trusted storage. The kit includes full source history in `kya.bundle`.
