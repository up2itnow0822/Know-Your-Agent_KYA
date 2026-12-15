#!/bin/sh
set -eu
umask 077
test "$(uname -sm)" = "Linux x86_64" || { echo "Install Lean 4.37.0 for this host manually." >&2; exit 1; }
version=4.37.0
name="lean-$version-linux"
sha=7b808df6098591a7f3ce1d473e7a6d55043683fc9fb35242db744ce871f25a43
root=${TOOLCHAIN_ROOT:-"$HOME/.local/share/webmcp-id"}
if [ -z "${TOOLCHAIN_ROOT:-}" ] && [ -x "/workspace/.toolchains/$name/bin/lean" ]; then
    root=/workspace/.toolchains
fi
mkdir -p "$root"
if [ ! -e "$root/$name" ]; then
    tmp=$(mktemp -d "$root/.install.XXXXXXXX")
    trap 'rm -rf -- "$tmp"' EXIT
    curl --fail --silent --show-error --location --proto '=https' --retry 3 -o "$tmp/$name.tar.zst" \
        "https://github.com/leanprover/lean4/releases/download/v$version/$name.tar.zst"
    (cd "$tmp" && printf '%s  %s\n' "$sha" "$name.tar.zst" | sha256sum -c -)
    tar --zstd -xf "$tmp/$name.tar.zst" -C "$tmp"
    mv -T -n "$tmp/$name" "$root/$name"
fi
"$root/$name/bin/lean" --version | grep -F "version $version,"
printf 'Lean tools available under %s/%s/bin\n' "$root" "$name"
